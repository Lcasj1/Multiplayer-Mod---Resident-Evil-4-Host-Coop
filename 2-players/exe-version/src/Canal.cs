using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;

// v108: dois arquivos que ficam abertos o tempo todo, no lugar de um arquivo novo a cada pacote. O jogo nao espera mais o Windows
// (nem o antivirus) abrir arquivo no meio do quadro. O outro lado disto esta no posicao.lua ("v108: dados").
//   canal2_exe.bin (programa -> jogo). O nome e a magia sao outros, para nunca misturar com o canal da versao de 4 jogadores
//     0      cabeca: magia, batida, eco (numero da cabeca do jogo que eu li), n (pacote do parceiro), status, ping, batida
//     4096   status, 2 bancos de 8 KB          24576  ping, 2 bancos de 1 KB
//     65536  pacotes: 4 bancos de 128 KB
//   canal2_jogo.bin (jogo -> programa)
//     0      cabeca: magia, numero, eco (batida que ele leu), pacote, sinal de vida, registro, numero
//     1024   sinal de vida, 2 bancos de 1 KB
//     65536  pacotes: 4 bancos de 128 KB; depois registros: 8 bancos de 128 KB (nome do arquivo, quebra de linha, conteudo)
// Todo bloco e { numero, tamanho, dados, numero }, no banco numero % bancos, e a cabeca so muda depois do bloco pronto: quem le ve o
// bloco inteiro ou espera. Cada lado so confia no outro enquanto o numero dele MUDA. Se parar por 1,5 s, voltam os arquivos .json.
static class Canal
{
    const uint MAGIA = 0x32433452;
    const int BANCO = 131072, BASE = 65536, VALE = 1500;
    static readonly object te = new object(), tj = new object();
    static FileStream de, meu;
    static readonly System.Diagnostics.Stopwatch rel = System.Diagnostics.Stopwatch.StartNew();
    static long Agora() { return rel.ElapsedMilliseconds; }
    static uint batida, ns, np, n;
    static uint cJogo, ecoJogo, npJogo, nvJogo, naJogo;
    static bool temEco;
    static long ecoEm = -1000000, pacoteEm = -1000000, vivoEm = -1000000;
    static string vivo = "";
    static string pasta = "";
    public static DateTime PacoteUtc = DateTime.MinValue;

    public static void Abrir(string p)
    {
        lock (te) lock (tj)
        {
            Fechar();
            pasta = p;
            try
            {
                de = Um(Path.Combine(p, "canal2_exe.bin"), BASE + 4 * BANCO);
                meu = Um(Path.Combine(p, "canal2_jogo.bin"), BASE + 12 * BANCO);
                batida = (uint)Environment.TickCount;
                n = 0;
                ns = np = batida;
                uint[] h = CabecaJogo(); // o que ja estava la e de outra vez
                if (h != null) { cJogo = h[1]; ecoJogo = h[2]; npJogo = h[3]; nvJogo = h[4]; naJogo = h[5]; }
                temEco = false; ecoEm = pacoteEm = vivoEm = -1000000; vivo = ""; PacoteUtc = DateTime.MinValue;
                CabecaSemTrava();
            }
            catch { Fechar(); }
        }
    }
    static FileStream Um(string arq, long tam)
    {
        // "temporario": o Windows segura na memoria e quase nao escreve no disco
        try { if (!File.Exists(arq)) File.WriteAllBytes(arq, new byte[0]); File.SetAttributes(arq, FileAttributes.Temporary); } catch { }
        var f = new FileStream(arq, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.ReadWrite | FileShare.Delete, 1);
        if (f.Length < tam) f.SetLength(tam);
        return f;
    }
    static void Fechar()
    {
        try { if (de != null) de.Dispose(); } catch { }
        try { if (meu != null) meu.Dispose(); } catch { }
        de = meu = null; ecoEm = -1000000;
    }

    static void Por(byte[] b, int o, uint v) { b[o] = (byte)v; b[o + 1] = (byte)(v >> 8); b[o + 2] = (byte)(v >> 16); b[o + 3] = (byte)(v >> 24); }
    static bool Encher(FileStream f, long pos, byte[] b, int tam)
    {
        f.Seek(pos, SeekOrigin.Begin);
        int i = 0;
        while (i < tam) { int r = f.Read(b, i, tam - i); if (r <= 0) return false; i += r; }
        return true;
    }

    // ---------------------------------------------------------------- programa -> jogo
    static void CabecaSemTrava()
    {
        batida++;
        byte[] h = new byte[28];
        Por(h, 0, MAGIA); Por(h, 4, batida); Por(h, 8, cJogo);
        Por(h, 12, n); Por(h, 16, ns); Por(h, 20, np); Por(h, 24, batida);
        de.Seek(0, SeekOrigin.Begin); de.Write(h, 0, h.Length); de.Flush();
    }
    public static void Cabeca() { lock (te) { if (de != null) try { CabecaSemTrava(); } catch { } } }
    static void Bloco(long pos, uint num, byte[] p, bool cabe)
    {
        int t = cabe ? p.Length : 0;
        byte[] b = new byte[t + 12];
        Por(b, 0, num); Por(b, 4, cabe ? (uint)t : 0xFFFFFFFF);
        if (t > 0) Array.Copy(p, 0, b, 8, t);
        Por(b, 8 + t, num);
        de.Seek(pos, SeekOrigin.Begin); de.Write(b, 0, b.Length); de.Flush();
    }
    // false = nao coube: vai pelo .json
    public static bool Parceiro(uint num, byte[] p)
    {
        lock (te)
        {
            if (de == null) return false;
            bool cabe = p.Length <= BANCO - 12;
            try { Bloco(BASE + (num % 4) * (long)BANCO, num, p, cabe); n = num; } catch { return false; }
            return cabe;
        }
    }
    public static void Status(byte[] p) { lock (te) { if (de != null && p.Length <= 8000) try { Bloco(4096 + ((ns + 1) % 2) * 8192, ns + 1, p, true); ns++; CabecaSemTrava(); } catch { } } }
    public static void Ping(byte[] p) { lock (te) { if (de != null && p.Length <= 1000) try { Bloco(24576 + ((np + 1) % 2) * 1024, np + 1, p, true); np++; CabecaSemTrava(); } catch { } } }

    // ---------------------------------------------------------------- jogo -> programa
    static uint[] CabecaJogo()
    {
        byte[] h = new byte[28];
        if (!Encher(meu, 0, h, 28)) return null;
        var r = new uint[7];
        for (int i = 0; i < 7; i++) r[i] = BitConverter.ToUInt32(h, i * 4);
        return r[0] == MAGIA && r[1] == r[6] ? r : null;
    }
    static byte[] BlocoJogo(long pos, uint num, int max)
    {
        byte[] a = new byte[8];
        if (!Encher(meu, pos, a, 8) || BitConverter.ToUInt32(a, 0) != num) return null;
        uint t = BitConverter.ToUInt32(a, 4);
        if (t > max - 12) return null;
        byte[] b = new byte[t + 4];
        if (!Encher(meu, pos + 8, b, b.Length) || BitConverter.ToUInt32(b, (int)t) != num) return null;
        Array.Resize(ref b, (int)t);
        return b;
    }
    // chamada a cada volta do laco (1 ms). Devolve o pacote novo do jogo, ou null
    public static byte[] Ler()
    {
        lock (tj)
        {
            if (meu == null) return null;
            try
            {
                uint[] h = CabecaJogo();
                if (h == null || h[1] == cJogo) return null;
                cJogo = h[1];
                if (h[2] != ecoJogo) { ecoJogo = h[2]; if (temEco) ecoEm = Agora(); temEco = true; }
                if (h[4] != nvJogo)
                {
                    byte[] v = BlocoJogo(1024 + (h[4] % 2) * 1024, h[4], 1024);
                    if (v != null) { vivo = Encoding.UTF8.GetString(v); vivoEm = Agora(); }
                    nvJogo = h[4];
                }
                if (h[5] != naJogo)
                {
                    uint dif = h[5] - naJogo; if (dif > 8) dif = 1;
                    for (uint x = h[5] - dif + 1; dif > 0; x++, dif--) Registro(BlocoJogo(BASE + (4 + x % 8) * (long)BANCO, x, BANCO));
                    naJogo = h[5];
                }
                if (h[3] != npJogo)
                {
                    byte[] p = BlocoJogo(BASE + (h[3] % 4) * (long)BANCO, h[3], BANCO);
                    npJogo = h[3];
                    if (p != null && p.Length > 12 && p[0] == (byte)'{' && p[p.Length - 1] == (byte)'}') { if (!SoSeed(p)) pacoteEm = Agora(); PacoteUtc = DateTime.UtcNow; return p; }
                }
            }
            catch { }
            return null;
        }
    }
    // v111: na tela inicial o jogo manda so a seed do proximo jogo novo ("so":1). Vai para os outros, mas ele ainda nao esta jogando
    static readonly byte[] MARCA_SO = Encoding.ASCII.GetBytes("\"so\":1");
    static bool SoSeed(byte[] p)
    {
        if (p.Length > 2000) return false;
        for (int i = 0; i + MARCA_SO.Length <= p.Length; i++)
        {
            int k = 0;
            while (k < MARCA_SO.Length && p[i + k] == MARCA_SO[k]) k++;
            if (k == MARCA_SO.Length) return true;
        }
        return false;
    }
    static void Registro(byte[] b)
    {
        if (b == null) return;
        int i = Array.IndexOf(b, (byte)'\n');
        if (i < 6 || i > 80) return;
        string nome = Encoding.ASCII.GetString(b, 0, i);
        if (!System.Text.RegularExpressions.Regex.IsMatch(nome, @"^[A-Za-z0-9_]+\.json\z")) return; // so registro, so nesta pasta
        byte[] c = new byte[b.Length - i - 1]; Array.Copy(b, i + 1, c, 0, c.Length);
        Disco.Depois(Path.Combine(pasta, nome), c);
    }

    // o jogo esta lendo o canal agora? (os .json so sao gravados quando nao esta)
    public static bool JogoUsa() { lock (tj) return meu != null && Agora() - ecoEm < VALE; }
    public static long PacoteHa() { lock (tj) return Agora() - pacoteEm; }
    public static bool SinalNovo(out string j) { lock (tj) { j = vivo; return Agora() - vivoEm < 8000; } }
}

// Gravacoes que ninguem precisa esperar: uma thread so para elas, e de cada arquivo so a mais nova.
static class Disco
{
    static readonly Dictionary<string, byte[]> fila = new Dictionary<string, byte[]>();
    static readonly AutoResetEvent tem = new AutoResetEvent(false);
    static bool ligado;
    public static void Depois(string arq, byte[] p)
    {
        lock (fila)
        {
            fila[arq] = p;
            if (!ligado) { ligado = true; var t = new Thread(Laco); t.IsBackground = true; t.Priority = ThreadPriority.BelowNormal; t.Start(); }
        }
        tem.Set();
    }
    static void Laco()
    {
        while (true)
        {
            tem.WaitOne(1000);
            while (true)
            {
                string a = null; byte[] p = null;
                lock (fila) { foreach (var x in fila) { a = x.Key; p = x.Value; break; } if (a != null) fila.Remove(a); }
                if (a == null) break;
                Receptor.GravarInteiro(a, p);
            }
        }
    }
}
