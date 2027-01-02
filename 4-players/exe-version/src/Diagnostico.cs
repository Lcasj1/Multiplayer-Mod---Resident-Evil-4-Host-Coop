using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

// v103: descobre o que falta para todos jogarem juntos e diz na janela e no F10 (campos m, d e h do status.json, e s de cada jogador).
// Antes, com os dois PCs ja conectados mas um jogador ainda na tela inicial, tudo dizia "esperando", igual a sem conexao nenhuma.
//
// Meu (m) = como esta o jogo deste PC:
//   fechado   o jogo nao esta aberto
//   pasta     o jogo aberto e de outra pasta, nao a que recebeu o mod
//   semdll    o dinput8.dll (REFramework) sumiu da pasta
//   reabrir   o jogo foi aberto antes do programa, ou roda os scripts de outra versao
//   refw      o jogo abriu e o REFramework nao
//   script    o REFramework abriu e os scripts do co-op nao
//   abrindo   o jogo acabou de abrir, ainda sem sinal do mod
//   erro      os scripts rodam, mas param num erro antes de mandar os dados
//   menu      o mod esta rodando; ainda na tela inicial, ou carregando
//   jogando   mandando os dados do jogo
// Ligacao (d):
//   parado, esperando (h = saiu: ja teve alguem; 2p: alguem tenta entrar com a versao de 2 jogadores), seu_ip, pc (ligado a sessao),
//   sem_resposta (motivo em h: radmin, casa, responde, mudo ou vazio), recusado (motivo do Rede: cheio ou versao)
// Cada jogador (s, no js do status.json): ok, ligando, fechado, mod, menu, chegando. Veja Rede.Estado.
static class Diagnostico
{
    public static string Jogo = "";
    public static string OutraPasta = "";    // pasta do re4.exe que esta aberto, quando nao e a do mod
    public static DateTime Instalado;        // hora em que os scripts foram gravados
    public static string Meu = "fechado", Lig = "parado", Dica = "", Erro = "";
    public static string MeusIps = "";
    public static int Pid { get { return pidAntes; } }
    public static bool JogoAberto;
    public static bool RefwTestado = true;   // o dinput8.dll da pasta e o mesmo que vem no programa
    public static bool RefwEstranho;         // o dinput8.dll da pasta nem e o REFramework
    static int versao;
    static Func<string> lerIps;
    static int icmp = -1;                    // -1 nao sei, 0 mudo, 1 respondeu
    static string icmpDe = "";
    static readonly Stopwatch rel = Stopwatch.StartNew();

    [System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr OpenProcess(int acesso, bool herda, int pid);
    [System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern bool QueryFullProcessImageName(IntPtr h, int modo, StringBuilder nome, ref int tam);
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    // pasta do jogo que esta aberto agora, ou null. So pergunta o caminho ao Windows; nao encosta no jogo.
    public static string PastaAberta(out int pid, out DateTime desde)
    {
        pid = 0; desde = DateTime.MinValue;
        Process[] l;
        try { l = Process.GetProcessesByName("re4"); } catch { return null; }
        string r = null;
        foreach (Process p in l)
        {
            using (p)
            {
                if (r != null) continue;
                r = "";
                try { pid = p.Id; } catch { }
                try { desde = p.StartTime; } catch { }
                IntPtr h = IntPtr.Zero;
                try
                {
                    h = OpenProcess(0x1000, false, pid); // so consulta limitada
                    var sb = new StringBuilder(1024);
                    int n = sb.Capacity;
                    if (h != IntPtr.Zero && QueryFullProcessImageName(h, 0, sb, ref n)) r = Path.GetDirectoryName(sb.ToString());
                }
                catch { }
                finally { try { if (h != IntPtr.Zero) CloseHandle(h); } catch { } }
            }
        }
        return r;
    }

    static string Limpa(string p)
    {
        try { return Path.GetFullPath(p).TrimEnd('\\', '/'); } catch { return p ?? ""; }
    }
    public static bool MesmaPasta(string a, string b) { return string.Equals(Limpa(a), Limpa(b), StringComparison.OrdinalIgnoreCase); }

    public static string Sha(byte[] b) { using (var s = SHA256.Create()) return BitConverter.ToString(s.ComputeHash(b)); }

    // compara o dinput8.dll da pasta com o que vem no programa
    public static void VerRefw(string dll, byte[] nosso)
    {
        try
        {
            byte[] b = File.ReadAllBytes(dll);
            RefwTestado = b.Length == nosso.Length && Sha(b) == Sha(nosso);
            RefwEstranho = !RefwTestado && Encoding.ASCII.GetString(b).IndexOf("REFramework", StringComparison.Ordinal) < 0;
        }
        catch { RefwTestado = true; RefwEstranho = false; }
    }

    public static void Iniciar(int v, Func<string> ips)
    {
        versao = v; lerIps = ips; MeusIps = ips();
        try { Olhar(); } catch { }
        var t = new Thread(delegate() { while (true) { try { Olhar(); } catch { } Thread.Sleep(1000); } });
        t.IsBackground = true;
        t.Start();
        var g = new Thread(delegate() { while (true) { try { Tocar(); } catch { } Thread.Sleep(5000); } });
        g.IsBackground = true;
        g.Start();
    }

    // v119: a memoria do jogo e a do Windows, uma linha por minuto em coop\memoria_log.txt. So pergunta ao Windows; nao encosta no jogo
    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    struct Mem { public uint n, uso; public ulong ram, ramLivre, total, livre, v, vLivre, x; }
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref Mem m);
    static long memEm = -60000;
    // v121: a memoria de video que o jogo usa e a que o Windows deixa para ele (as vezes a placa enche com 3 amigos e o FPS cai ou o jogo fecha).
    // So leitura, uma vez por minuto. Os pedacos de memoria passados vao com folga, em zeros.
    [System.Runtime.InteropServices.DllImport("gdi32.dll")] static extern int D3DKMTEnumAdapters2(byte[] x);
    [System.Runtime.InteropServices.DllImport("gdi32.dll")] static extern int D3DKMTQueryVideoMemoryInfo(byte[] x);
    [System.Runtime.InteropServices.DllImport("gdi32.dll")] static extern int D3DKMTCloseAdapter(byte[] x);
    static string Video(int pid)
    {
        IntPtr jogo = OpenProcess(0x400, false, pid); // so consulta
        if (jogo == IntPtr.Zero) return "";
        IntPtr lista = System.Runtime.InteropServices.Marshal.AllocHGlobal(64 * 20);
        try
        {
            int P = IntPtr.Size;
            var e = new byte[64]; e[0] = 64; // cabem 64 placas de 20 bytes cada
            BitConverter.GetBytes(lista.ToInt64()).CopyTo(e, P);
            if (D3DKMTEnumAdapters2(e) != 0) return "";
            int n = Math.Min(BitConverter.ToInt32(e, 0), 64); ulong usa = 0, deixa = 0;
            for (int i = 0; i < n; i++)
            {
                int placa = System.Runtime.InteropServices.Marshal.ReadInt32(lista, i * 20);
                var q = new byte[128]; BitConverter.GetBytes(jogo.ToInt64()).CopyTo(q, 0); // grupo 0 (a memoria da propria placa) ja e zero
                BitConverter.GetBytes(placa).CopyTo(q, P); // ordem: processo, placa, grupo, deixa, usa
                int b = 16;
                if (D3DKMTQueryVideoMemoryInfo(q) == 0 && BitConverter.ToUInt64(q, b + 8) > usa) { deixa = BitConverter.ToUInt64(q, b); usa = BitConverter.ToUInt64(q, b + 8); }
                var f = new byte[16]; BitConverter.GetBytes(placa).CopyTo(f, 0); D3DKMTCloseAdapter(f);
            }
            return usa == 0 ? "" : string.Format(System.Globalization.CultureInfo.InvariantCulture, " | video {0:0.00} de {1:0.00} GB", usa / 1e9, deixa / 1e9);
        }
        catch { return ""; }
        finally { System.Runtime.InteropServices.Marshal.FreeHGlobal(lista); CloseHandle(jogo); }
    }
    static void Memoria(int pid, long agora)
    {
        if (agora - memEm < 60000 || pid == 0) return;
        memEm = agora;
        try
        {
            double jogo; using (var p = Process.GetProcessById(pid)) jogo = p.PrivateMemorySize64 / 1e9;
            string video = ""; try { video = Video(pid); } catch { }
            var m = new Mem(); m.n = (uint)System.Runtime.InteropServices.Marshal.SizeOf(typeof(Mem));
            if (!GlobalMemoryStatusEx(ref m) || m.total == 0) return;
            string arq = Arq("memoria_log.txt");
            if (File.Exists(arq) && new FileInfo(arq).Length > 200000) File.Delete(arq);
            File.AppendAllText(arq, string.Format(System.Globalization.CultureInfo.InvariantCulture, "{0:dd/MM HH:mm} jogo {1:0.00} GB | Windows {2:0.0} de {3:0.0} GB ({4:0}%) | RAM {5}%{6}\r\n",
                DateTime.Now, jogo, (m.total - m.livre) / 1e9, m.total / 1e9, 100.0 * (m.total - m.livre) / m.total, m.uso, video));
        }
        catch { }
    }

    static string Arq(string n) { return Path.Combine(Jogo, @"reframework\data\coop\" + n); }
    static double Idade(string p) { var f = new FileInfo(p); return f.Exists ? (DateTime.UtcNow - f.LastWriteTimeUtc).TotalSeconds : 1e9; }

    static int pidAntes;
    static long pidVisto;      // quando este programa viu o jogo aberto
    static bool sinal;         // este jogo ja deu sinal do mod
    static int versaoScripts;
    static long ipsEm;

    public static void Olhar()
    {
        long agora = rel.ElapsedMilliseconds;
        // o Radmin pode ser ligado depois do programa: antes o IP dele so aparecia abrindo tudo de novo
        if (agora - ipsEm > 5000) { ipsEm = agora; string n = lerIps(); if (n.Length > 0) MeusIps = n; }

        int pid; DateTime desde;
        string pasta = PastaAberta(out pid, out desde);
        bool gravando = Canal.PacoteHa() < 3000 || Idade(Arq("local.json")) < 3; // o jogo esta mandando dados agora
        JogoAberto = pasta != null || gravando;
        if (pasta == null && gravando) { Meu = "jogando"; return; }
        if (pasta == null) { pidAntes = 0; OutraPasta = ""; Meu = File.Exists(Path.Combine(Jogo, "dinput8.dll")) ? "fechado" : "semdll"; return; }
        Memoria(pid, agora);
        if (pid != pidAntes) { pidAntes = pid; pidVisto = agora; sinal = false; versaoScripts = 0; Erro = ""; }
        if (pasta.Length > 0 && !MesmaPasta(pasta, Jogo)) { OutraPasta = pasta; Meu = "pasta"; return; }
        OutraPasta = "";

        // vivo.json: o posicao.lua grava a cada 2 s, tambem na tela inicial: {"n":3,"v":103,"e":""}
        string vivo = Arq("vivo.json");
        double idade = Idade(vivo);
        string pelo;
        bool canal = Canal.SinalNovo(out pelo);
        if (canal || idade < 8)
        {
            string j = canal ? pelo : "";
            if (!canal) try { j = Encoding.UTF8.GetString(RE4Coop.LerSemTrancar(vivo)); } catch { } // sem trancar: o jogo pode estar gravando
            Match m = Regex.Match(j, "\"v\"\\s*:\\s*(\\d+)");
            if (m.Success) { sinal = true; versaoScripts = int.Parse(m.Groups[1].Value); }
            Match e = Regex.Match(j, "\"e\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"");
            if (m.Success) Erro = e.Success ? e.Groups[1].Value : "";
        }
        bool antes = desde != DateTime.MinValue && desde < Instalado;
        if (sinal)
        {
            if (versaoScripts != versao) Meu = "reabrir";
            else if (gravando) Meu = "jogando";
            else Meu = Erro.Length > 0 ? "erro" : "menu";
            return;
        }
        if (antes) { Meu = "reabrir"; return; }
        if (!File.Exists(Path.Combine(Jogo, "dinput8.dll"))) { Meu = "semdll"; return; }
        double aberto = desde != DateTime.MinValue ? (DateTime.Now - desde).TotalSeconds : (agora - pidVisto) / 1000.0;
        if (aberto < 90) { Meu = "abrindo"; return; }
        // o REFramework comeca um registro novo cada vez que o jogo abre
        var log = new FileInfo(Path.Combine(Jogo, "re2_framework_log.txt"));
        Meu = log.Exists && desde != DateTime.MinValue && log.LastWriteTime >= desde ? "script" : "refw";
    }

    // o PC do endereco digitado esta na rede? So quando ninguem respondeu na porta do co-op
    static void Tocar()
    {
        IPAddress d = Rede.IpHost();
        if (d == null || Rede.Hospedando || Rede.Ligado() || SteamPonte.Ativa) { icmp = -1; return; }
        string ip = d.ToString();
        if (ip != icmpDe) { icmpDe = ip; icmp = -1; }
        try
        {
            using (var p = new System.Net.NetworkInformation.Ping())
                icmp = p.Send(d, 1500).Status == System.Net.NetworkInformation.IPStatus.Success ? 1 : 0;
        }
        catch { icmp = 0; }
    }

    static bool DeCasa(string ip) { return ip.StartsWith("192.168.") || ip.StartsWith("10.") || Regex.IsMatch(ip, @"^172\.(1[6-9]|2\d|3[01])\."); }

    // o que este PC conta aos outros sobre o jogo dele
    public static int Sinais()
    {
        string m = Meu;
        int s = 0;
        if (JogoAberto) s |= Rede.ABERTO;
        if (m == "menu" || m == "jogando" || m == "erro" || m == "abrindo") s |= Rede.MOD;
        if (m == "jogando") s |= Rede.JOGANDO;
        return s;
    }

    public static void Calcular(string modo)
    {
        Dica = "";
        if (modo == "parado") { Lig = "parado"; return; }
        if (Rede.Ligado()) { Lig = "pc"; return; }
        if (Rede.Hospedando) { Lig = "esperando"; Dica = Rede.Bateu2p() ? "2p" : SteamPonte.ParceiroNaSala ? "ligando" : Rede.JaTeve() ? "saiu" : SteamPonte.Ativa ? "steam" : ""; return; }
        if (Rede.Motivo.Length > 0) { Lig = "recusado"; return; }
        if (SteamPonte.Ativa) { Lig = "sem_resposta"; Dica = SteamPonte.Porque == "" ? "steam" : "steam_" + SteamPonte.Porque; return; }
        IPAddress d = Rede.IpHost();
        string ip = d == null ? "" : d.ToString();
        Lig = "sem_resposta";
        if ((", " + MeusIps + ",").Contains(", " + ip + ",")) Lig = "seu_ip";
        else if (Rede.EsperandoHa() < 4000) Dica = "";
        else if (icmp == 1 && icmpDe == ip) Dica = "responde";
        else if (ip.StartsWith("26.") && !Regex.IsMatch(MeusIps, @"(^|, )26\.")) Dica = "radmin";
        else if (DeCasa(ip)) Dica = "casa";
        else if (icmp == 0 && icmpDe == ip) Dica = "mudo";
    }

    // campos novos do status.json (os scripts antigos nao olham para eles)
    public static string Campos()
    {
        return ",\"m\":\"" + Meu + "\",\"d\":\"" + Lig + "\",\"h\":\"" + Dica + "\",\"via\":\"" + (SteamPonte.Ativa ? "steam" : "ip") + "\"";
    }

    // ---- textos da janela
    static string T(string pt, string en) { return RE4Coop.En ? en : pt; }

    public static string FraseMeu()
    {
        switch (Meu)
        {
            case "fechado": return T("Seu jogo: fechado. Abra o RE4 pela Steam.", "Your game: closed. Start RE4 from Steam.");
            case "pasta": return T("Seu jogo: o RE4 aberto fica em outra pasta, sem o mod:\n    ", "Your game: the RE4 that is running is in another folder, without the mod:\n    ") + OutraPasta
                + T("\n  Aperte I nesta janela para instalar o mod la.", "\n  Press I in this window to install the mod there.");
            case "semdll": return T("Seu jogo: o dinput8.dll (REFramework) sumiu da pasta do jogo. Quase sempre foi o antivirus.\n  Veja o historico dele. Com o jogo fechado, aperte T aqui para por o arquivo de novo.",
                "Your game: dinput8.dll (REFramework) is gone from the game folder. It is usually the antivirus.\n  Check its history. With the game closed, press T here to put the file back.");
            case "reabrir": return T("Seu jogo: ja estava aberto antes deste programa, ou usa os scripts de outra versao.\n  Feche o RE4 e abra de novo, com esta janela aberta.",
                "Your game: it was already open before this program, or it runs scripts from another version.\n  Close RE4 and start it again with this window open.");
            case "refw": return T("Seu jogo: abriu sem o mod (o REFramework nao carregou). Feche o RE4 e abra de novo.", "Your game: it started without the mod (REFramework did not load). Close RE4 and start it again.") + OfertaRefw();
            case "script": return T("Seu jogo: o REFramework abriu, mas os scripts do co-op nao. Feche o RE4 e abra de novo.", "Your game: REFramework loaded, but the co-op scripts did not. Close RE4 and start it again.") + OfertaRefw();
            case "abrindo": return T("Seu jogo: abrindo...", "Your game: starting...");
            case "erro": return T("Seu jogo: o mod parou num erro: ", "Your game: the mod stopped on an error: ") + Erro;
            case "menu": return T("Seu jogo: mod funcionando. Voce ainda nao esta jogando: carregue um save ou comece um jogo.", "Your game: the mod is running. You are not playing yet: load a save or start a game.");
        }
        return T("Seu jogo: mod funcionando e jogando.", "Your game: the mod is running and you are playing.");
    }
    static string OfertaRefw()
    {
        if (RefwTestado) return "";
        return T("\n  Se continuar assim: feche o jogo e aperte T aqui para usar o REFramework testado com este mod.", "\n  If it keeps happening: close the game and press T here to use the REFramework tested with this mod.");
    }

    public static string FraseLig()
    {
        switch (Lig)
        {
            case "parado": return T("Conexao: aperte F10 no jogo e escolha Hospedar ou Entrar.", "Connection: press F10 in the game and pick Host or Join.");
            case "esperando":
                if (Dica == "2p") return T("Conexao: alguem esta tentando entrar com o RE4Coop de 2 jogadores. Todos precisam deste mesmo RE4Coop-4P.",
                    "Connection: someone is trying to join with the 2-player RE4Coop. Everyone needs this same RE4Coop-4P.");
                if (Dica == "ligando") return T("Conexao: tem gente na sala da Steam. Ligando os PCs...", "Connection: someone is in the Steam room. Connecting the PCs...");
                if (Dica == "steam") return T("Conexao: sala da Steam aberta. Esperando alguem aceitar o convite. Tambem da para entrar pelo seu IP.", "Connection: Steam room open. Waiting for someone to accept the invite. Joining with your IP works too.");
                if (Dica == "saiu") return T("Conexao: todos sairam ou a conexao caiu. Esperando voltarem.", "Connection: everyone left or the connection dropped. Waiting for them to come back.");
                return T("Conexao: hospedando. Ninguem entrou ainda. Os outros precisam clicar em Entrar com o seu IP (so um dos 4 clica em Hospedar).",
                    "Connection: hosting. Nobody has joined yet. The others have to click Join with your IP (only one of you clicks Host).");
            case "recusado": return Rede.Motivo == "cheio" ? T("Conexao: ja tem 4 jogadores nesse jogo.", "Connection: there are already 4 players in that game.")
                : T("Conexao: versoes diferentes. Os 4 precisam deste mesmo RE4Coop-4P.", "Connection: different versions. All 4 need this same RE4Coop-4P.");
            case "seu_ip": return T("Conexao: esse IP e o deste PC. Use o IP de quem hospeda.", "Connection: that IP is this PC's own. Use the host's IP.");
            case "sem_resposta":
                switch (Dica)
                {
                    case "steam": return T("Conexao: ligando com quem hospeda pela Steam...", "Connection: connecting to the host through Steam...");
                    case "steam_saiu": return T("Conexao: quem hospedava saiu da sala ou fechou o jogo. Quando a sala abrir de novo, voce entra sozinho.",
                        "Connection: the host left the room or closed the game. When the room opens again, you join on your own.");
                    case "steam_falhou": return T("Conexao: a Steam ainda nao conseguiu ligar os dois PCs. O motivo aparece no F10, na aba Conexao.",
                        "Connection: Steam still couldn't connect the two PCs. F10, Connection tab, shows why.");
                    case "radmin": return T("Conexao: o IP e do Radmin, mas o Radmin VPN esta desligado neste PC. Ligue e entre na mesma rede dos outros.",
                        "Connection: that is a Radmin IP, but Radmin VPN is off on this PC. Turn it on and join the same network as the others.");
                    case "casa": return T("Conexao: sem resposta. Esse IP e de rede de casa e so funciona na mesma casa. Peca o que comeca com 26.",
                        "Connection: no answer. That is a home network IP and only works in the same house. Ask for the one that starts with 26.");
                    case "responde": return T("Conexao: o PC de quem hospeda esta na rede, mas o RE4Coop-4P dele nao respondeu. Ele precisa estar com este mesmo programa aberto e clicar em Hospedar.\n  Se ja fez isso, o Firewall do Windows dele pode estar bloqueando.",
                        "Connection: the host's PC is on the network, but their RE4Coop-4P did not answer. They need this same program open and have to click Host.\n  If they already did, their Windows Firewall may be blocking it.");
                    case "mudo": return T("Conexao: nenhuma resposta desse IP. Confira o numero e se voces estao na mesma rede do Radmin.",
                        "Connection: no answer from that IP. Check the number and that you are all on the same Radmin network.");
                }
                return T("Conexao: procurando quem hospeda...", "Connection: looking for the host...");
        }
        string l = ""; int n = 1;
        for (int i = 1; i <= Rede.MAX; i++)
        {
            string e = Rede.Estado(i), x = "";
            if (e == "") continue;
            n++;
            if (e == "ok") x = T("jogando", "playing");
            else if (e == "ligando") x = T("vendo como esta o jogo dele...", "checking their game...");
            else if (e == "fechado") x = T("com o jogo fechado", "their game is closed");
            else if (e == "mod") x = T("com o jogo aberto, mas sem o mod rodando. Ele deve ler a janela do RE4Coop dele", "game open, but the mod is not running. They should read their RE4Coop window");
            else if (e == "menu") x = T("ainda na tela inicial ou carregando", "still on the title screen or loading");
            else x = T("jogando, mas os dados nao chegam. Tentando em pedacos menores...", "playing, but the data is not arriving. Trying smaller pieces...");
            l += "\n    P" + i + ": " + x;
        }
        return T("Conexao: ", "Connection: ") + n + T(" de 4 PCs conectados (voce e o P", " of 4 PCs connected (you are P") + Rede.Eu + ")." + l;
    }

    // mostra na janela so quando muda e fica igual por 2 s, e guarda no conexao_log.txt (sem IP) para mandar a quem for ajudar
    static string visto = "", dito = "";
    static long vistoEm;
    public static void Mostrar(string modo)
    {
        string f = "  " + FraseMeu() + "\n  " + FraseLig();
        long agora = rel.ElapsedMilliseconds;
        if (f != visto) { visto = f; vistoEm = agora; }
        if (f == dito || agora - vistoEm < 2000) return;
        dito = f;
        Console.WriteLine("\n" + f + "\n");
        Anotar(modo + " | " + Meu + (Erro.Length > 0 ? " (" + Erro + ")" : "") + " | " + Lig + (Dica.Length > 0 ? " (" + Dica + ")" : "")
            + " | P" + Rede.Eu + " v" + versao + Rede.Motivo + Estados() + (Rede.Partes() ? " | em pedacos" : "") + (RefwTestado ? "" : " | outro REFramework"));
    }
    static string Estados() { string s = ""; for (int i = 1; i <= Rede.MAX; i++) { string e = Rede.Estado(i); if (e != "") s += " P" + i + "=" + e; } return s; }
    public static void Anotar(string s)
    {
        try
        {
            string p = Arq("conexao_log.txt");
            if (File.Exists(p) && new FileInfo(p).Length > 200000) File.Delete(p);
            File.AppendAllText(p, DateTime.Now.ToString("dd/MM HH:mm:ss") + " " + s + "\r\n");
        }
        catch { }
    }
}
