using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

// Rede da versao de 4 jogadores. Quem hospeda e o jogador 1; os convidados sao 2, 3 e 4.
//  * O host confere cada convidado (ele devolve um numero mandado ao endereco dele), da um lugar e manda a lista de quem esta.
//  * Todo mundo recebe o pacote de todo mundo. Convidado para convidado vai DIRETO quando os dois PCs se alcancam (Radmin VPN,
//    mesma rede) e o caminho nao e pior; senao o host repassa. O remetente diz no pacote para quem o host precisa repassar.
//  * v7: um convidado pode vir pela Steam (Steam.cs). Ele aparece aqui como 127.0.0.1 numa porta so dele, entao os outros nao recebem
//    esse endereco e o host repassa. Quem veio pela Steam e quem veio por IP jogam na mesma sessao.
//  * O pacote vai comprimido (cai para menos da metade: menos pedacos na internet, menos perda) e numerado: repetido ou
//    atrasado e jogado fora, venha pelo caminho que vier.
//  * Quem cai e volta em ate 1 minuto fica com o mesmo numero de jogador.
//  * Cada um conta ao host como esta o jogo dele (I) e de quem recebe dados; o host junta tudo na lista. Assim todos sabem quem
//    ainda esta na tela inicial, com o jogo fechado ou sem o mod, em vez de parecer que ninguem conectou.
//  * Ha rede que deixa passar o ping, que e pequeno, e joga fora pacote partido. Se alguem avisa por 4 s que nao recebe, o pacote
//    vai para ele em pedacos de ate 1000 bytes (F), que passam inteiros. Fora desse caso, vai inteiro.
// Mensagens: 'R' '4' 'Q' tipo ... H ola, C confere, W lista, N recusado, I como esta o jogo, D dados, F pedaco, P ping, O pong, X saiu
static class Rede
{
    public const int MAX = 4;
    public const int VIVO_MS = 5000;        // sem nada dele por este tempo = saiu
    const int GUARDA_LUGAR = 60000;         // lugar guardado para quem caiu
    static UdpClient udp;
    static string pasta;
    static readonly Stopwatch relogio = Stopwatch.StartNew();
    static readonly object trava = new object();

    class Par
    {
        public int slot;
        public IPEndPoint ep;               // onde ele esta (visto pelo host)
        public byte[] cid = new byte[8];    // quem e (fica gravado no PC dele)
        public bool ligado;
        public long visto = -1000000;       // ultima vez que chegou algo dele (direto ou repassado)
        public long dado = -1000000;        // ultimo pacote do jogo
        public uint seq; public bool temSeq;
        public double ping = -1, medio = -1;
        public int pingHost = -1;           // ping dele com o host (o host conta)
        public int hist;                    // ultimos 8 pings diretos: bit 1 = voltou
        public bool esperaPong;
        public bool direto;
        public byte[] pendente;             // ultimo pacote ainda nao gravado
        public long gravados, recebidos, perdidos;
        public double maior = -1; public long picos;
        public int sinais, recebe;          // como esta o jogo dele, e de quem ele recebe dados (bit = numero do jogador)
        public long sinalEm = -1000000;
        public bool partes;                 // para ele, so em pedacos
        public long[] desde = new long[MAX + 1], ult = new long[MAX + 1]; // desde quando mando a ele os dados de cada um
    }
    static readonly Par[] par = new Par[MAX + 1];

    public static bool Hospedando;
    public static int Eu = 0;               // meu numero; 0 = fora de uma sessao
    public static string Motivo = "";       // por que nao entrou: cheio, versao
    public static int VersaoDele = 0;
    static int versao;
    static IPEndPoint host;                 // convidado: onde esta o host
    static byte[] desafio = new byte[8];
    static byte[] ficha = new byte[8];      // senha desta sessao (sorteada pelo host)
    static byte[] meuCid = new byte[8];
    static byte numAntes;                   // convidado: o numero que eu tinha, para pedir o mesmo quando o host abre o programa de novo
    static readonly HMACSHA256 segredo = new HMACSHA256(); // chave sorteada a cada abertura
    static uint minhaSeq;
    public const int ABERTO = 1, MOD = 2, JOGANDO = 4;
    public static int MeusSinais;
    static long de2p = -1000000, comecouEm; // alguem com a versao de 2 jogadores bateu aqui; quando pedi para hospedar ou entrar
    static bool jaTeve;                     // ja teve alguem comigo nesta sessao
    static long ultimaLista = -1000000, ultimoOla = -1000000;
    static readonly AutoResetEvent chegou = new AutoResetEvent(false);

    public static long Agora() { return relogio.ElapsedMilliseconds; }

    public static void Iniciar(UdpClient u, string pastaDados, int v, byte[] cid)
    {
        udp = u; pasta = pastaDados; versao = v; meuCid = cid;
        for (int i = 1; i <= MAX; i++) { par[i] = new Par(); par[i].slot = i; }
        // numero que sempre cresce, tambem quando o programa e aberto de novo (menos de 64 pacotes por segundo)
        minhaSeq = (uint)((long)(DateTime.UtcNow - new DateTime(2026, 1, 1)).TotalSeconds * 64);
        try { udp.Client.ReceiveBufferSize = 1 << 21; udp.Client.SendBufferSize = 1 << 20; } catch { }
        Canal.Abrir(pasta);
        LimparArquivos();
        var t = new Thread(Laco); t.IsBackground = true; t.Priority = ThreadPriority.AboveNormal; t.Start();
        var g = new Thread(Gravador); g.IsBackground = true; g.Start();
    }

    // tecla I: o mod foi para a pasta de outra copia do jogo
    public static void TrocarPasta(string p) { Parar(); lock (trava) pasta = p; Canal.Abrir(p); LimparArquivos(); }
    public static void LimparArquivos()
    {
        for (int i = 1; i <= MAX; i++) Arquivo.GravarInteiro(Path.Combine(pasta, "remote_" + i + ".json"), Encoding.ASCII.GetBytes("{}"));
        Arquivo.GravarInteiro(Path.Combine(pasta, "remote_n.json"), Encoding.ASCII.GetBytes(Contadores()));
    }

    // ---------------------------------------------------------------- comandos do menu
    static void Zerar()
    {
        for (int i = 1; i <= MAX; i++)
        {
            Par p = par[i]; long g = p.gravados;
            par[i] = new Par(); par[i].slot = i; par[i].gravados = g;
        }
        Eu = 0; Motivo = ""; VersaoDele = 0; host = null; ultimaLista = -1000000; ultimoOla = -1000000;
        desafio = new byte[8]; ficha = new byte[8]; comecouEm = Agora(); jaTeve = false; de2p = -1000000; lock (montando) montando.Clear();
    }
    public static void Hospedar()
    {
        lock (trava)
        {
            if (Hospedando) return;
            SairSemTrava(); Zerar();
            using (var r = RandomNumberGenerator.Create()) r.GetBytes(ficha);
            Hospedando = true; Eu = 1; par[1].cid = meuCid;
        }
    }
    public static void Entrar(IPEndPoint h)
    {
        lock (trava) { if (!MesmoIp(host, h)) numAntes = 0; SairSemTrava(); Zerar(); Hospedando = false; host = h; }
    }
    public static void Parar() { lock (trava) { SairSemTrava(); Zerar(); Hospedando = false; } }
    static void SairSemTrava()
    {
        if (Eu == 0) return;
        byte[] x = Cabeca('X', 13); x[12] = (byte)Eu;
        for (int v = 0; v < 3; v++)
            for (int i = 1; i <= MAX; i++) if (i != Eu && par[i].ligado && par[i].ep != null) Mandar(x, par[i].ep);
    }

    // ---------------------------------------------------------------- pecas
    static byte[] Cabeca(char tipo, int tam)
    {
        byte[] b = new byte[tam];
        b[0] = (byte)'R'; b[1] = (byte)'4'; b[2] = (byte)'Q'; b[3] = (byte)tipo;
        Array.Copy(ficha, 0, b, 4, 8);
        return b;
    }
#if TESTE
    static void Mandar(byte[] b, IPEndPoint d) { Teste.Mandar(udp, (byte[])b.Clone(), d); }
#else
    static void Mandar(byte[] b, IPEndPoint d) { try { udp.Send(b, b.Length, d); } catch { } }
#endif
    static bool Iguais(byte[] a, int ia, byte[] b, int ib, int n) { for (int i = 0; i < n; i++) if (a[ia + i] != b[ib + i]) return false; return true; }
    static bool Zeros(byte[] a) { foreach (byte x in a) if (x != 0) return false; return true; }
    static byte[] Numero(IPEndPoint de) { return segredo.ComputeHash(Encoding.ASCII.GetBytes(de.ToString())); }
    static bool Vivo(Par p) { return p.ligado && Agora() - p.visto < VIVO_MS; }
    static bool MesmoIp(IPEndPoint a, IPEndPoint b) { return a != null && b != null && a.Address.Equals(b.Address); }

    public static byte[] Comprimir(byte[] c)
    {
        using (var ms = new MemoryStream())
        {
            using (var d = new DeflateStream(ms, CompressionLevel.Optimal, true)) d.Write(c, 0, c.Length);
            return ms.ToArray();
        }
    }
    static byte[] Abrir(byte[] b, int de)
    {
        using (var e = new MemoryStream(b, de, b.Length - de))
        using (var d = new DeflateStream(e, CompressionMode.Decompress))
        using (var s = new MemoryStream())
        {
            byte[] q = new byte[16384]; int n;
            while ((n = d.Read(q, 0, q.Length)) > 0) { s.Write(q, 0, n); if (s.Length > 300000) return null; }
            byte[] r = s.ToArray();
            return r.Length > 2 && r[0] == (byte)'{' && r[r.Length - 1] == (byte)'}' ? r : null;
        }
    }

    // ---------------------------------------------------------------- quem recebe
    static void Laco()
    {
        var de = new IPEndPoint(IPAddress.Any, 0);
        while (true)
        {
            try
            {
                byte[] p = udp.Receive(ref de);
                if (p.Length < 12 || p[0] != 'R' || p[1] != '4' || p[2] != 'Q')
                {
                    if (p.Length == 12 && p[0] == 'P' && p[1] == 'I' && p[2] == 'N' && p[3] == 'G') de2p = Agora();
                    continue;
                }
                lock (trava) Tratar(p, new IPEndPoint(de.Address, de.Port));
            }
            catch { Thread.Sleep(1); }
        }
    }

    static void Tratar(byte[] p, IPEndPoint de)
    {
        char tipo = (char)p[3];
        if (tipo == 'H') { if (Hospedando) Ola(p, de); return; }
        if (tipo == 'C') // o host quer conferir que este endereco e meu mesmo
        {
            if (Hospedando || !MesmoIp(host, de)) return;
            Array.Copy(p, 4, desafio, 0, 8); MandarOla(); return;
        }
        if (tipo == 'N')
        {
            if (Hospedando || !MesmoIp(host, de) || p.Length < 17 || Agora() - ultimaLista < VIVO_MS) return;
            Motivo = p[12] == 2 ? "versao" : "cheio"; VersaoDele = BitConverter.ToInt32(p, 13); return;
        }
        if (tipo == 'W') { if (!Hospedando && MesmoIp(host, de)) Lista(p, de); return; }
        // daqui para baixo so quem esta na sessao (sabe a ficha)
        if (Eu == 0 || !Iguais(p, 4, ficha, 0, 8) || p.Length < 13) return;
        int s = p[12];
        if (s < 1 || s > MAX || s == Eu) return;
        Par q = par[s];
        if (!q.ligado) return;
        if (Hospedando && !(q.ep != null && q.ep.Equals(de))) return; // para o host, cada um fala so por si
        if (tipo == 'F' && p.Length > 17) { byte[] t = Juntar(p, de); if (t != null) Tratar(t, de); return; }
        if (tipo == 'I' && p.Length >= 15 && Hospedando) { q.sinais = p[13]; q.recebe = p[14]; q.sinalEm = q.visto = Agora(); return; }
        if (tipo == 'P' && p.Length >= 21)
        {
            byte[] o = Cabeca('O', 21); o[12] = (byte)Eu; Array.Copy(p, 13, o, 13, 8); Mandar(o, de);
            q.visto = Agora();
        }
        else if (tipo == 'O' && p.Length >= 21)
        {
            double ms = (relogio.ElapsedTicks - BitConverter.ToInt64(p, 13)) * 1000.0 / Stopwatch.Frequency;
            if (ms < 0 || ms > 5000) return;
            q.ping = ms; q.medio = q.medio < 0 ? ms : q.medio * 0.8 + ms * 0.2; q.hist |= 1; q.esperaPong = false; q.visto = Agora();
            if (ms > q.maior) q.maior = ms;
            if (ms > 80) q.picos++;
        }
        else if (tipo == 'X') { q.ligado = Hospedando ? false : s != 1 && q.ligado; q.dado = q.visto = -1000000; if (!Hospedando && s == 1) { ultimaLista = -1000000; q.ligado = false; } }
        else if (tipo == 'D' && p.Length > 20) Dados(p, q);
    }

    static void Dados(byte[] p, Par q)
    {
        uint n = BitConverter.ToUInt32(p, 14);
        long agora = Agora();
        int dif = (int)(n - q.seq);
        if (q.temSeq && dif <= 0 && agora - q.dado < 3000) return; // repetido ou atrasado
        if (q.temSeq && dif > 1 && dif < 200) q.perdidos += dif - 1;
        byte[] j;
        try { j = Abrir(p, 18); } catch { return; }
        if (j == null) return;
        if (Hospedando && p[13] != 0) // repassa a quem ele nao alcanca direto
        {
            int m = p[13]; p[13] = 0;
            for (int i = 2; i <= MAX; i++) if ((m & (1 << i)) != 0 && i != q.slot && Vivo(par[i]) && par[i].ep != null) MandarDado(p, par[i], q.slot);
        }
        q.seq = n; q.temSeq = true; q.dado = q.visto = agora; q.recebidos++;
        q.pendente = j;
        chegou.Set();
    }

    // ---------------------------------------------------------------- pedacos
    static ushort idPeca;
    const int PEDACO = 1000;
    static void MandarDado(byte[] d, Par q, int origem)
    {
        long agora = Agora();
        if (agora - q.ult[origem] > 2000 || q.desde[origem] == 0) q.desde[origem] = agora;
        q.ult[origem] = agora;
        if (!q.partes && agora - q.sinalEm < 3000 && (q.recebe & (1 << origem)) == 0 && agora - q.desde[origem] > 4000) q.partes = true;
        int total = (d.Length + PEDACO - 1) / PEDACO;
        if (!(q.partes || d.Length > 60000) || total < 2 || total > 255) { Mandar(d, q.ep); return; }
        idPeca++;
        for (int i = 0; i < total; i++)
        {
            int a = (int)((long)d.Length * i / total), b = (int)((long)d.Length * (i + 1) / total);
            byte[] f = Cabeca('F', 17 + b - a); f[12] = (byte)Eu;
            f[13] = (byte)(idPeca & 255); f[14] = (byte)(idPeca >> 8); f[15] = (byte)i; f[16] = (byte)total;
            Array.Copy(d, a, f, 17, b - a); Mandar(f, q.ep);
        }
    }
    class Monte { public string de; public int id, faltam; public byte[][] partes; }
    static readonly List<Monte> montando = new List<Monte>();
    static byte[] Juntar(byte[] p, IPEndPoint de)
    {
        int id = p[13] | p[14] << 8, i = p[15], total = p[16]; string quem = de.ToString();
        if (total < 2 || i >= total) return null;
        lock (montando)
        {
            Monte m = montando.Find(delegate(Monte x) { return x.id == id && x.de == quem; });
            if (m == null || m.partes.Length != total)
            {
                m = new Monte { de = quem, id = id, faltam = total, partes = new byte[total][] };
                montando.Add(m);
                if (montando.Count > 16) montando.RemoveAt(0);
            }
            if (m.partes[i] != null) return null;
            m.partes[i] = new byte[p.Length - 17]; Array.Copy(p, 17, m.partes[i], 0, p.Length - 17);
            if (--m.faltam > 0) return null;
            montando.Remove(m);
            using (var ms = new MemoryStream())
            {
                foreach (byte[] x in m.partes) ms.Write(x, 0, x.Length);
                byte[] r = ms.ToArray();
                return r.Length > 20 && r[0] == 'R' && r[1] == '4' && r[2] == 'Q' && r[3] == 'D' ? r : null;
            }
        }
    }

    // ---------------------------------------------------------------- entrar (lado do host)
    static void Ola(byte[] p, IPEndPoint de)
    {
        if (p.Length < 40) return;                      // a resposta nunca e maior do que o que chegou
        byte[] num = Numero(de);
        if (!Iguais(p, 24, num, 0, 8)) { byte[] c = new byte[12]; Array.Copy(p, c, 4); c[3] = (byte)'C'; Array.Copy(num, 0, c, 4, 8); Mandar(c, de); return; }
        int v = BitConverter.ToInt32(p, 12);
        if (v != versao) { Recusar(2, de); return; }
        byte[] cid = new byte[8]; Array.Copy(p, 16, cid, 0, 8);
        Par lugar = null; long agora = Agora();
        for (int i = 2; i <= MAX; i++) if (!Zeros(par[i].cid) && Iguais(par[i].cid, 0, cid, 0, 8)) lugar = par[i];
        if (lugar == null && p[32] >= 2 && p[32] <= MAX && Zeros(par[p[32]].cid)) lugar = par[p[32]]; // o host voltou: cada um pede o numero que tinha
        if (lugar == null) // novo: lugar nunca usado, senao o vago ha mais tempo (o de quem caiu fica guardado 1 minuto)
        {
            foreach (Par x in par)
            {
                if (x == null || x.slot == 1 || Vivo(x)) continue;
                if (lugar == null || (Zeros(x.cid) && !Zeros(lugar.cid)) || (Zeros(x.cid) == Zeros(lugar.cid) && x.visto < lugar.visto)) lugar = x;
            }
            if (lugar != null && !Zeros(lugar.cid) && agora - lugar.visto < GUARDA_LUGAR && lugar.ligado) lugar = null;
        }
        if (lugar == null) { Recusar(1, de); return; }
        if (!Iguais(lugar.cid, 0, cid, 0, 8))
        {
            Par novo = new Par(); novo.slot = lugar.slot; novo.gravados = lugar.gravados; novo.cid = cid;
            par[lugar.slot] = novo; lugar = novo;
        }
        lugar.ep = de; lugar.ligado = true; lugar.visto = agora; lugar.temSeq = lugar.temSeq && agora - lugar.dado < 3000;
        MandarListas();
    }
    static void Recusar(byte por, IPEndPoint de)
    {
        byte[] n = new byte[17]; n[0] = (byte)'R'; n[1] = (byte)'4'; n[2] = (byte)'Q'; n[3] = (byte)'N'; n[12] = por;
        Array.Copy(BitConverter.GetBytes(versao), 0, n, 13, 4); Mandar(n, de);
    }
    // a lista de quem esta: ficha, seu numero, e para cada jogador: numero, ligado, ip, porta, ping com o host, quem e;
    // no fim, de cada um: como esta o jogo dele, de quem ele recebe e ha quanto tempo ele disse isso
    static void MandarListas()
    {
        for (int i = 2; i <= MAX; i++)
        {
            if (!Vivo(par[i]) || par[i].ep == null) continue;
            byte[] w = Cabeca('W', 13 + MAX * 21); w[12] = (byte)i;
            for (int k = 1; k <= MAX; k++)
            {
                Par q = par[k]; int o = 13 + (k - 1) * 18;
                w[o] = (byte)k; w[o + 1] = (byte)(k == 1 || Vivo(q) ? 1 : 0);
                if (q.ep != null && !IPAddress.IsLoopback(q.ep.Address)) { Array.Copy(q.ep.Address.GetAddressBytes(), 0, w, o + 2, 4); Array.Copy(BitConverter.GetBytes((ushort)q.ep.Port), 0, w, o + 6, 2); }
                Array.Copy(BitConverter.GetBytes((short)(q.medio < 0 ? -1 : Math.Min(5000, Math.Round(q.medio)))), 0, w, o + 8, 2);
                Array.Copy(q.cid, 0, w, o + 10, 8);
                int z = 13 + MAX * 18 + (k - 1) * 3;
                w[z] = (byte)(k == 1 ? MeusSinais : q.sinais); w[z + 1] = (byte)(k == 1 ? DeQuem() : q.recebe);
                w[z + 2] = (byte)(k == 1 ? 0 : Math.Min(255, (Agora() - q.sinalEm) / 100));
            }
            Mandar(w, par[i].ep);
        }
    }

    // ---------------------------------------------------------------- entrar (lado do convidado)
    static void MandarOla()
    {
        if (host == null) return;
        byte[] h = new byte[40]; h[0] = (byte)'R'; h[1] = (byte)'4'; h[2] = (byte)'Q'; h[3] = (byte)'H';
        Array.Copy(BitConverter.GetBytes(versao), 0, h, 12, 4); Array.Copy(meuCid, 0, h, 16, 8); Array.Copy(desafio, 0, h, 24, 8); h[32] = numAntes;
        ultimoOla = Agora(); Mandar(h, host);
    }
    static void Lista(byte[] p, IPEndPoint de)
    {
        if (p.Length < 13 + MAX * 21 || p[12] < 2 || p[12] > MAX) return;
        long agora = Agora();
        Array.Copy(p, 4, ficha, 0, 8);
        Eu = numAntes = p[12]; Motivo = ""; ultimaLista = agora; host = de;
        for (int k = 1; k <= MAX; k++)
        {
            int o = 13 + (k - 1) * 18;
            byte[] cid = new byte[8]; Array.Copy(p, o + 10, cid, 0, 8);
            Par q = par[k];
            if (!Iguais(q.cid, 0, cid, 0, 8)) { Par novo = new Par(); novo.slot = k; novo.gravados = q.gravados; novo.cid = cid; par[k] = novo; q = novo; }
            bool lig = p[o + 1] == 1;
            if (lig && !q.ligado) q.visto = agora;
            q.ligado = lig; q.pingHost = BitConverter.ToInt16(p, o + 8);
            int z = 13 + MAX * 18 + (k - 1) * 3;
            q.sinais = p[z]; q.recebe = p[z + 1]; q.sinalEm = p[z + 2] == 255 ? -1000000 : agora - p[z + 2] * 100;
            if (k == 1) { q.ep = de; q.visto = agora; }
            else
            {
                byte[] ip = new byte[4]; Array.Copy(p, o + 2, ip, 0, 4);
                int porta = BitConverter.ToUInt16(p, o + 6);
                q.ep = porta == 0 ? null : new IPEndPoint(new IPAddress(ip), porta);
                if (lig && k != Eu) q.visto = agora; // quem diz se ele esta e o host
            }
        }
    }

    // ---------------------------------------------------------------- o que o programa chama
    // chamada a cada 250 ms: pings, lista, ola
    static int volta;
    public static void Manter()
    {
        lock (trava)
        {
            long agora = Agora(); volta++;
            if (Hospedando) { if (volta % 2 == 0) MandarListas(); }
            else if (host != null)
            {
                if (agora - ultimaLista > 1500 && agora - ultimoOla >= 450) MandarOla();
                if (agora - ultimaLista > VIVO_MS && Eu != 0) { Eu = 0; for (int i = 1; i <= MAX; i++) par[i].ligado = false; } // o host sumiu
            }
            if (Eu == 0) return;
            if (!Hospedando && volta % 2 == 0 && par[1].ep != null)
            {
                byte[] s = Cabeca('I', 15); s[12] = (byte)Eu; s[13] = (byte)MeusSinais; s[14] = (byte)DeQuem(); Mandar(s, par[1].ep);
            }
            for (int i = 1; i <= MAX; i++) if (i != Eu && Vivo(par[i])) jaTeve = true;
            for (int i = 1; i <= MAX; i++)
            {
                Par q = par[i];
                if (i == Eu || q.ep == null || !Vivo(q)) { q.direto = false; q.hist = 0; q.esperaPong = false; if (i != Eu) q.medio = q.ping = -1; continue; }
                q.hist = (q.hist << 1) & 0xFF; // o bit deste ping entra quando voltar
                byte[] pg = Cabeca('P', 21); pg[12] = (byte)Eu; Array.Copy(BitConverter.GetBytes(relogio.ElapsedTicks), 0, pg, 13, 8);
                Mandar(pg, q.ep);
                if (Hospedando || i == 1) { q.direto = true; continue; }
                int n = 0; for (int b = 1; b < 8; b++) if ((q.hist & (1 << b)) != 0) n++;
                double via = par[1].medio >= 0 && q.pingHost >= 0 ? par[1].medio + q.pingHost : 9999;
                q.direto = q.direto ? n >= 4 && q.medio <= via + 25 : n >= 6 && q.medio <= via + 10; // com folga, para nao ficar trocando
            }
        }
    }

    // de quem chegam dados do jogo agora (bit = numero do jogador)
    static int DeQuem() { int m = 0; for (int i = 1; i <= MAX; i++) if (i != Eu && Vivo(par[i]) && Agora() - par[i].dado < 3000) m |= 1 << i; return m; }

    // ---- para o Diagnostico
    // o host que eu procuro e este processo da Steam?
    public static bool VaiPara(int porta) { lock (trava) return host != null && host.Port == porta && IPAddress.IsLoopback(host.Address); }
    public static IPAddress IpHost() { lock (trava) return host == null ? null : host.Address; }
    public static bool Ligado() { lock (trava) { if (Eu == 0) return false; if (!Hospedando) return true; for (int i = 2; i <= MAX; i++) if (Vivo(par[i])) return true; return false; } }
    public static bool JaTeve() { return jaTeve; }
    public static bool Bateu2p() { return Agora() - de2p < 4000; }
    public static long EsperandoHa() { return Agora() - comecouEm; }
    public static bool Partes() { lock (trava) { for (int i = 1; i <= MAX; i++) if (par[i].partes) return true; return false; } }
    // ok, ligando (ainda nao sei), fechado, mod, menu ou chegando; "" = nao esta na sessao, ou sou eu
    public static string Estado(int i)
    {
        lock (trava)
        {
            Par q = par[i]; long agora = Agora();
            if (Eu == 0 || i == Eu || !Vivo(q)) return "";
            if (agora - q.dado < 3000) return "ok";
            if (agora - q.sinalEm > 4000) return "ligando";
            if ((q.sinais & ABERTO) == 0) return "fechado";
            if ((q.sinais & MOD) == 0) return "mod";
            return (q.sinais & JOGANDO) == 0 ? "menu" : "chegando";
        }
    }

    public static bool AlguemOuve() { lock (trava) { for (int i = 1; i <= MAX; i++) if (i != Eu && Vivo(par[i])) return Eu != 0; return false; } }

    public static int UltimoTamanho;
    public static void MandarPacote(byte[] json)
    {
        byte[] z = Comprimir(json);
        lock (trava)
        {
            if (Eu == 0) return;
            byte[] d = Cabeca('D', 18 + z.Length); d[12] = (byte)Eu;
            Array.Copy(BitConverter.GetBytes(++minhaSeq), 0, d, 14, 4); Array.Copy(z, 0, d, 18, z.Length);
            UltimoTamanho = d.Length;
            int repassar = 0;
            for (int i = 1; i <= MAX; i++)
            {
                if (i == Eu || i == 1 || !Vivo(par[i])) continue;
                if (par[i].ep != null && (Hospedando || par[i].direto)) MandarDado(d, par[i], Eu); else if (!Hospedando) repassar |= 1 << i; // sem endereco (veio pela Steam): so pelo host
            }
            if (!Hospedando && par[1].ep != null) { d[13] = (byte)repassar; MandarDado(d, par[1], Eu); }
        }
    }

    static int PingDe(int i)
    {
        Par q = par[i];
        if (Eu == 0 || i == Eu || !Vivo(q) || Agora() - q.dado > 3000) return -1;
        double v = q.direto ? q.medio : (par[1].medio >= 0 && q.pingHost >= 0 ? par[1].medio + q.pingHost : -1);
        return v < 0 ? -1 : Math.Max(1, (int)Math.Round(v));
    }

    // ping.json: ping = o pior dos que estao jogando; j = ping de cada jogador (-1 = nao esta)
    public static string PingJson()
    {
        lock (trava)
        {
            int pior = -1; string j = "";
            for (int i = 1; i <= MAX; i++) { int v = PingDe(i); if (v > pior) pior = v; j += (i > 1 ? "," : "") + v; }
            return "{\"ping\":" + pior + ",\"j\":[" + j + "]}";
        }
    }
    // status.json: eu, quantos estao, e de cada um: k numero, on ligado, c quem e, p ping, d direto
    public static string StatusJson()
    {
        lock (trava)
        {
            var b = new StringBuilder(); int nq = 0;
            for (int i = 1; i <= MAX; i++)
            {
                Par q = par[i]; bool on = Eu != 0 && (i == Eu || Vivo(q));
                if (on) nq++;
                b.Append(i > 1 ? "," : "").Append("{\"k\":").Append(i).Append(",\"on\":").Append(on ? 1 : 0)
                 .Append(",\"c\":\"").Append(BitConverter.ToString(q.cid).Replace("-", "")).Append("\",\"p\":").Append(PingDe(i)).Append(",\"d\":").Append(q.direto ? 1 : 0).Append(",\"s\":\"").Append(Estado(i)).Append("\"}");
            }
            return "\"eu\":" + Eu + ",\"max\":" + MAX + ",\"nq\":" + nq + ",\"motivo\":\"" + Motivo + "\",\"vh\":" + VersaoDele + ",\"js\":[" + b + "]";
        }
    }
    public static long Movimento() { lock (trava) { long n = minhaSeq; for (int i = 1; i <= MAX; i++) n += par[i].recebidos; return n; } }
    static long recAntes, perAntes;
    public static string Resumo(bool en)
    {
        lock (trava)
        {
            var b = new StringBuilder(); long rec = 0, per = 0;
            for (int i = 1; i <= MAX; i++)
            {
                rec += par[i].recebidos; per += par[i].perdidos;
                if (i == Eu || !Vivo(par[i]) || Eu == 0) continue;
                b.Append("  P").Append(i).Append(": ").Append(PingDe(i)).Append(" ms").Append(!Hospedando && i != 1 && !par[i].direto ? (en ? " (via host)" : " (pelo host)") : "");
            }
            long r = rec - recAntes, p = per - perAntes; recAntes = rec; perAntes = per;
            string t = (Eu == 0 ? "--" : "P" + Eu) + b;
            if (r + p > 0) t += (en ? "   lost: " : "   perdidos: ") + Math.Max(0, (int)Math.Round(100.0 * p / (r + p))) + "%";
            return t;
        }
    }

    // ---------------------------------------------------------------- grava para o jogo ler (outra thread: quem recebe nunca espera o disco)
    static string Contadores()
    {
        string s = "{\"n\":["; for (int i = 1; i <= MAX; i++) s += (i > 1 ? "," : "") + par[i].gravados;
        return s + "]}";
    }
    // Com o jogo lendo o canal, nada disto vai para arquivo. Os .json que sobraram ficam vazios, para um pacote velho nunca valer.
    static void Gravador()
    {
        bool usava = false;
        while (true)
        {
            chegou.WaitOne(200);
            bool usa = Canal.JogoUsa(), algum = false, arquivo = false;
            if (usa && !usava) { try { LimparArquivos(); } catch { } }
            usava = usa;
            for (int i = 1; i <= MAX; i++)
            {
                byte[] p;
                lock (trava) { p = par[i].pendente; par[i].pendente = null; }
                if (p == null) continue;
                long g; lock (trava) g = ++par[i].gravados;
                bool cabe = Canal.Jogador(i, (uint)g, p);
                if (!usa || !cabe) { Arquivo.GravarInteiro(Path.Combine(pasta, "remote_" + i + ".json"), p); arquivo = true; }
                algum = true;
            }
            if (algum) Canal.Cabeca();
            if (arquivo) { string c; lock (trava) c = Contadores(); Arquivo.GravarInteiro(Path.Combine(pasta, "remote_n.json"), Encoding.ASCII.GetBytes(c)); }
        }
    }
}

static class Arquivo
{
    // v79: troca o arquivo inteiro de uma vez (o jogo ve o pacote velho ou o novo, nunca a metade)
    [System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern bool MoveFileEx(string de, string para, int flags);
    static bool Trocar(string de, string para)
    {
        if (Path.DirectorySeparatorChar == '\\') return MoveFileEx(de, para, 1);
        File.Delete(para); File.Move(de, para); return true; // so nos testes fora do Windows
    }
    // grava inteiro num arquivo temporario e troca de nome por cima do certo. Se o jogo estiver lendo naquela hora
    // (a troca falha enquanto o arquivo esta aberto), tenta de novo; depois de 30 tentativas grava direto.
    public static bool GravarInteiro(string arq, byte[] p)
    {
        string tmp = arq + ".tmp";
        try
        {
            using (var fs = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None)) fs.Write(p, 0, p.Length);
            for (int i = 0; i < 30; i++)
            {
                if (Trocar(tmp, arq)) return true;
                if (i < 20) Thread.SpinWait(4000); else Thread.Sleep(1);
            }
        }
        catch { }
        for (int i = 0; i < 5; i++)
        {
            try
            {
                using (var fs = new FileStream(arq, FileMode.Create, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete)) fs.Write(p, 0, p.Length);
                return true;
            }
            catch { Thread.Sleep(2); }
        }
        return false;
    }
}
