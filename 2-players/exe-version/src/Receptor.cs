using System;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Threading;

// Recebe numa thread propria e mede o ping (ida e volta) com pacotes PING/PONG.
// v57: o arquivo remote.json e gravado por outra thread. Antes a gravacao era feita na mesma thread que
// responde o PING; quando o disco (ou o antivirus olhando o arquivo) demorava, os pacotes faziam fila,
// a resposta atrasava e o ping pulava para 100 ms ou mais. Agora quem recebe nunca espera o disco:
// so guarda o ultimo pacote, e o gravador grava sempre o mais novo (os velhos da fila sao pulados).
static class Receptor
{
    static UdpClient udp;
    public static IPEndPoint destino;   // null = ainda sem parceiro (hospedando, esperando)
    public static bool Hospedando;      // hospedar: o parceiro e quem mandar pacote primeiro
    public static string remote;
    static readonly Stopwatch relogio = Stopwatch.StartNew();
    static double ping = -1, pingMedio = -1;
    static long ultimoRec = -1;
    public static long Rec;
    public static long PingPicos;       // v57: quantos pings passaram de 80 ms (mostrado na janela)
    public static double PingMaior = -1;

    // Hospedando: so vira parceiro quem devolve, no PONG, o numero que mandamos no PING para o endereco dele. Assim um pacote
    // solto da internet (ou com endereco falso) nao toma a sessao nem faz este PC mandar dados para um desconhecido.
    // O convidado de qualquer versao ja devolve o PONG. O numero sai do endereco + um segredo desta abertura do programa.
    static readonly System.Security.Cryptography.HMACSHA256 segredo = new System.Security.Cryptography.HMACSHA256(); // chave sorteada
    static long ultimoDele = -100000;
    static byte[] Numero(IPEndPoint de) { return segredo.ComputeHash(System.Text.Encoding.ASCII.GetBytes(de.ToString())); }

    // true = este pacote e do parceiro e pode ser tratado
    static bool Aceitar(byte[] p, IPEndPoint de)
    {
        IPEndPoint d = destino;
        if (!Hospedando) return d != null && d.Address.Equals(de.Address);
        long agora = relogio.ElapsedMilliseconds;
        bool atual = d != null && d.Equals(de);
        // ja ha um parceiro ativo; so ele pode trocar de porta (abriu o programa de novo)
        if (!atual && d != null && !d.Address.Equals(de.Address) && agora - ultimoDele < 5000) return false;
        if (Comeca(p, "PONG") && p.Length >= 12)
        {
            byte[] n = Numero(de);
            bool certo = true;
            for (int i = 0; i < 8; i++) if (p[4 + i] != n[i]) certo = false;
            if (certo)
            {
                if (!atual) { Zerar(); Chegou(); ultimoDele = agora; destino = new IPEndPoint(de.Address, de.Port); }
                return false; // este PONG e so o aperto de mao, nao mede o ping
            }
        }
        if (atual) { ultimoDele = agora; return true; }
        if (p.Length < 12) return false; // a resposta nunca e maior do que o que chegou
        byte[] c = new byte[12];
        c[0] = (byte)'P'; c[1] = (byte)'I'; c[2] = (byte)'N'; c[3] = (byte)'G';
        Array.Copy(Numero(de), 0, c, 4, 8);
        udp.Send(c, c.Length, de);
        return false;
    }

    // v103: aviso pequeno entre os programas (INF1, 12 bytes): versao e como esta o jogo de cada um. As versoes antigas ignoram
    // pacotes de 12 bytes que nao sejam PING ou PONG. Sem ele, um jogador na tela inicial parecia "nao conectado".
    public const int ABERTO = 1, MOD = 2, JOGANDO = 4, RECEBO = 8, SEI_PARTES = 16;
    static long ultimoPc = -100000, ultimaInfo = -100000, desdeDestino, pcDesde;
    static int versaoDele, sinaisDele;
    static bool Ha(long quando, long ms) { return relogio.ElapsedMilliseconds - quando < ms; }
    public static bool PcLigado() { return destino != null && Ha(ultimoPc, 3000); }       // o programa do parceiro respondeu
    public static bool Recebendo() { return PcLigado() && Vivo(); }                       // chegam dados do jogo dele
    public static int SinaisDele() { return Ha(ultimaInfo, 3000) ? sinaisDele : (Ha(pcDesde, 3000) ? -2 : -1); } // -1 = programa antigo, -2 = ainda nao sei
    static void Chegou() { long a = relogio.ElapsedMilliseconds; if (a - ultimoPc >= 3000) pcDesde = a; ultimoPc = a; }
    public static int VersaoDele() { return PcLigado() && Ha(ultimaInfo, 3000) ? versaoDele : 0; }
    public static long EsperandoHa() { return relogio.ElapsedMilliseconds - desdeDestino; }

    // troca de parceiro: nada do anterior pode valer para o novo
    public static void Zerar()
    {
        ultimoRec = -1; ping = -1; pingMedio = -1;
        ultimoPc = ultimaInfo = -100000; versaoDele = 0; sinaisDele = 0; desdeDestino = relogio.ElapsedMilliseconds;
        Partes = false; enviandoDesde = -1; lock (montando) montando.Clear();
    }

    public static void MandarInfo(int versao, byte sinais)
    {
        IPEndPoint d = destino;
        if (d == null) return;
        byte[] p = new byte[12];
        p[0] = (byte)'I'; p[1] = (byte)'N'; p[2] = (byte)'F'; p[3] = (byte)'1';
        p[4] = (byte)(versao & 255); p[5] = (byte)(versao >> 8); p[6] = sinais;
        try { udp.Send(p, p.Length, d); } catch { }
    }

    // v103: o pacote do jogo tem uns 6 KB e viaja partido pela rede (5 pedacos). Ha rede que deixa passar o PING, que e pequeno, e
    // joga fora pacote partido. Se o parceiro (v103 ou mais nova) avisa por 4 s que nao recebe nada, o programa parte o pacote
    // em pedacos de ate 1000 bytes, que passam inteiros. Fora desse caso, tudo vai como antes.
    public static bool Partes;
    static long enviandoDesde = -1, ultimoEnvio = -100000;
    static ushort idParte;
    const int PEDACO = 1000;
    public static void Enviar(byte[] c)
    {
        IPEndPoint d = destino;
        if (d == null) return;
        long agora = relogio.ElapsedMilliseconds;
        if (enviandoDesde < 0 || agora - ultimoEnvio > 2000) enviandoDesde = agora;
        ultimoEnvio = agora;
        bool sabe = Ha(ultimaInfo, 3000) && (sinaisDele & SEI_PARTES) != 0;
        if (sabe && !Partes && (sinaisDele & RECEBO) == 0 && agora - enviandoDesde > 4000) Partes = true;
        int total = (c.Length + PEDACO - 1) / PEDACO;
        if (!sabe || !(Partes || c.Length > 60000) || total > 255 || total < 2) { udp.Send(c, c.Length, d); return; }
        idParte++;
        for (int i = 0; i < total; i++)
        {
            int de = (int)((long)c.Length * i / total), ate = (int)((long)c.Length * (i + 1) / total);
            byte[] p = new byte[8 + ate - de];
            p[0] = (byte)'P'; p[1] = (byte)'A'; p[2] = (byte)'R'; p[3] = (byte)'T';
            p[4] = (byte)(idParte & 255); p[5] = (byte)(idParte >> 8); p[6] = (byte)i; p[7] = (byte)total;
            Array.Copy(c, de, p, 8, ate - de);
            udp.Send(p, p.Length, d);
        }
    }

    // junta os pedacos; devolve o pacote inteiro quando chega o ultimo que faltava
    class Monte { public int id, faltam; public byte[][] partes; }
    static readonly System.Collections.Generic.List<Monte> montando = new System.Collections.Generic.List<Monte>();
    static byte[] Juntar(byte[] p)
    {
        int id = p[4] | p[5] << 8, i = p[6], total = p[7];
        if (total < 2 || i >= total) return null;
        lock (montando)
        {
            Monte m = montando.Find(delegate(Monte x) { return x.id == id; });
            if (m == null || m.partes.Length != total)
            {
                m = new Monte { id = id, faltam = total, partes = new byte[total][] };
                montando.Add(m);
                if (montando.Count > 4) montando.RemoveAt(0);
            }
            if (m.partes[i] != null) return null;
            byte[] c = new byte[p.Length - 8];
            Array.Copy(p, 8, c, 0, c.Length);
            m.partes[i] = c;
            if (--m.faltam > 0) return null;
            // completo: os mais velhos que ele nao interessam mais
            montando.RemoveRange(0, montando.IndexOf(m) + 1);
            using (var ms = new MemoryStream())
            {
                foreach (byte[] x in m.partes) ms.Write(x, 0, x.Length);
                return ms.ToArray();
            }
        }
    }

    static byte[] pendente;             // ultimo pacote do parceiro ainda nao gravado
    static readonly object trava = new object();
    static readonly AutoResetEvent chegou = new AutoResetEvent(false);

    public static void Iniciar(UdpClient u, IPEndPoint d, string arqRemoto)
    {
        udp = u; destino = d; remote = arqRemoto;
        try { udp.Client.ReceiveBufferSize = 1 << 20; } catch { }
        var t = new Thread(Laco);
        t.IsBackground = true;
        t.Priority = ThreadPriority.AboveNormal;
        t.Start();
        var g = new Thread(Gravador);
        g.IsBackground = true;
        g.Start();
    }

    static bool Comeca(byte[] p, string s)
    {
        if (p.Length < 12) return false;
        for (int i = 0; i < 4; i++) if (p[i] != s[i]) return false;
        return true;
    }

    static void Laco()
    {
        var de = new IPEndPoint(IPAddress.Any, 0);
        while (true)
        {
            try
            {
                byte[] p = udp.Receive(ref de);
                if (!Aceitar(p, de)) continue;
                Chegou();
                if (Comeca(p, "PART")) { p = Juntar(p); if (p == null) continue; }
                if (Comeca(p, "PING"))
                {
                    p[1] = (byte)'O'; // devolve como PONG, com o mesmo tempo
                    udp.Send(p, p.Length, destino);
                }
                else if (Comeca(p, "PONG"))
                {
                    long t0 = BitConverter.ToInt64(p, 4);
                    double ms = (relogio.ElapsedTicks - t0) * 1000.0 / Stopwatch.Frequency;
                    if (ms >= 0 && ms < 5000)
                    {
                        ping = ms;
                        if (ms > 80) PingPicos++;
                        if (ms > PingMaior) PingMaior = ms;
                        pingMedio = pingMedio < 0 ? ms : pingMedio * 0.8 + ms * 0.2;
                    }
                }
                else if (p.Length == 12 && Comeca(p, "INF1"))
                {
                    versaoDele = p[4] | p[5] << 8; sinaisDele = p[6];
                    ultimaInfo = relogio.ElapsedMilliseconds;
                }
                else if (p.Length > 12)
                {
                    lock (trava) pendente = p;
                    chegou.Set();
                    Rec++;
                    ultimoRec = relogio.ElapsedMilliseconds;
                }
            }
            catch { Thread.Sleep(1); }
        }
    }

    // v79: troca o arquivo inteiro de uma vez (o jogo ve o pacote velho ou o novo, nunca a metade)
    [System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern bool MoveFileEx(string de, string para, int flags);
    const int MOVEFILE_REPLACE_EXISTING = 1;
    static long contador;

    // grava inteiro num arquivo temporario e troca de nome por cima do certo. Se o jogo estiver lendo naquela hora
    // (a troca falha enquanto o arquivo esta aberto), tenta de novo a cada 1 ms; depois de 15 tentativas grava direto.
    public static bool GravarInteiro(string arq, byte[] p)
    {
        string tmp = arq + ".tmp";
        try
        {
            using (var fs = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None))
                fs.Write(p, 0, p.Length);
            // primeiro tenta de novo quase na hora (o jogo segura o arquivo por menos de 1 ms), depois a cada 1 ms
            for (int i = 0; i < 30; i++)
            {
                if (MoveFileEx(tmp, arq, MOVEFILE_REPLACE_EXISTING)) return true;
                if (i < 20) Thread.SpinWait(4000); else Thread.Sleep(1);
            }
        }
        catch { }
        // jeito antigo (v65): grava direto sem trancar
        for (int i = 0; i < 5; i++)
        {
            try
            {
                using (var fs = new FileStream(arq, FileMode.Create, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete))
                    fs.Write(p, 0, p.Length);
                return true;
            }
            catch { Thread.Sleep(2); }
        }
        return false;
    }

    public static void Esvaziar(string arq)
    {
        GravarInteiro(arq, System.Text.Encoding.ASCII.GetBytes("{}"));
        GravarInteiro(Path.Combine(Path.GetDirectoryName(arq), "remote_n.json"), System.Text.Encoding.ASCII.GetBytes("{\"n\":0}"));
    }

    // grava so o pacote mais novo
    // v79: antes gravava direto no remote.json enquanto o jogo lia (o jogo abria o arquivo vazio ou pela metade
    // varias vezes por segundo: o pacote era perdido, os inimigos e o boneco davam tranco e o log enchia de erro).
    // Agora grava inteiro e troca de uma vez, e depois grava remote_n.json com um contador, para o jogo so ler o
    // remote.json quando chega pacote novo.
    static void Gravador()
    {
        bool usava = false;
        while (true)
        {
            chegou.WaitOne(200);
            byte[] p;
            lock (trava) { p = pendente; pendente = null; }
            // v108: com o jogo lendo o canal, nada disto vai para arquivo. Os .json ficam vazios, para um pacote velho nunca valer
            bool usa = Canal.JogoUsa();
            if (usa && !usava) Esvaziar(remote);
            usava = usa;
            if (p == null) continue;
            contador++;
            bool cabe = Canal.Parceiro((uint)contador, p);
            if (usa && cabe) { Canal.Cabeca(); continue; }
            if (GravarInteiro(remote, p))
            {
                string arqN = Path.Combine(Path.GetDirectoryName(remote), "remote_n.json");
                GravarInteiro(arqN, System.Text.Encoding.ASCII.GetBytes("{\"n\":" + contador + "}"));
            }
            Canal.Cabeca(); // so depois do arquivo: um pacote grande demais para o canal e lido de la
        }
    }

    public static void MandarPing()
    {
        try
        {
            byte[] pg = new byte[12];
            pg[0] = (byte)'P'; pg[1] = (byte)'I'; pg[2] = (byte)'N'; pg[3] = (byte)'G';
            Array.Copy(BitConverter.GetBytes(relogio.ElapsedTicks), 0, pg, 4, 8);
            if (destino != null) udp.Send(pg, pg.Length, destino);
        }
        catch { }
    }

    static bool Vivo()
    {
        long sem = ultimoRec < 0 ? -1 : relogio.ElapsedMilliseconds - ultimoRec;
        return sem >= 0 && sem < 3000;
    }

    public static string PingTexto()
    {
        string t = Vivo() && pingMedio >= 0 ? ((int)Math.Round(pingMedio)) + " ms" : "--";
        if (PingMaior >= 0) t += "  (maior " + (int)Math.Round(PingMaior) + " ms, " + PingPicos + " acima de 80 ms)";
        PingMaior = -1; PingPicos = 0;
        return t;
    }

    // lido pelo script do jogo: ping medio, ultimo ping e ms desde o ultimo pacote do parceiro
    public static string Json()
    {
        bool v = Vivo();
        long sem = ultimoRec < 0 ? -1 : relogio.ElapsedMilliseconds - ultimoRec;
        return "{\"ping\":" + (v && pingMedio >= 0 ? (int)Math.Round(pingMedio) : -1)
            + ",\"ult\":" + (v && ping >= 0 ? (int)Math.Round(ping) : -1)
            + ",\"sem\":" + sem + "}";
    }
}
