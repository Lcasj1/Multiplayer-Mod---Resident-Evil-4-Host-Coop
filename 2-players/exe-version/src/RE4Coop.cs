using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Reflection;
using System.Text.RegularExpressions;
using System.Threading;
using System.Collections.Generic;

// v81: quem fez e o que e este programa (aparece em Propriedades > Detalhes no Windows)
[assembly: AssemblyTitle("RE4 Coop")]
[assembly: AssemblyDescription("Two-player online co-op mod for Resident Evil 4 (2023). Installs the mod scripts and connects the two PCs.")]
[assembly: AssemblyProduct("RE4 Coop (Multiplayer Mod - Resident Evil 4)")]
[assembly: AssemblyCompany("Kovacs")]
[assembly: AssemblyCopyright("Mod by Kovacs. Includes REFramework by praydog (MIT License).")]
[assembly: AssemblyVersion("114.0.0.0")]
[assembly: AssemblyFileVersion("114.0.0.0")]
[assembly: AssemblyInformationalVersion("v114")]

class RE4Coop
{
    const int Porta = 27400;
    const int Versao = 114; // a mesma do coop_versao no posicao.lua
    // v74: relogio do Windows em 1 ms (sem isso o Sleep do laco dormia ~15 ms e o pacote saia ate 15 ms atrasado)
    [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
    // Clicar dentro da janela preta (selecao rapida do Windows) parava o Console.WriteLine e, com ele, a conexao inteira.
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool GetConsoleMode(IntPtr h, out uint m);
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool SetConsoleMode(IntPtr h, uint m);
    static void SemSelecaoRapida()
    {
        try
        {
            IntPtr h = GetStdHandle(-10);
            uint m;
            if (GetConsoleMode(h, out m)) SetConsoleMode(h, (m & ~0x40u) | 0x80u); // tira ENABLE_QUICK_EDIT_MODE
        }
        catch { }
    }
    const string Pasta = "RESIDENT EVIL 4  BIOHAZARD RE4";

    // v71: idioma escolhido no menu do jogo (coop/menu.json, campo idioma). Sem menu.json = instalacao nova = ingles.
    public static bool En = true;
    static string T(string pt, string en) { return En ? en : pt; }
    static void LerIdioma(string jogo)
    {
        try
        {
            string p = Path.Combine(jogo, @"reframework\data\coop\menu.json");
            if (!File.Exists(p)) { En = true; return; }
            string j = System.Text.Encoding.UTF8.GetString(LerSemTrancar(p));
            if (j.Trim().Length == 0) return;
            En = !Regex.IsMatch(j, "\"idioma\"\\s*:\\s*\"pt\""); // v81: os outros idiomas do menu veem esta janela em ingles
        }
        catch { }
    }

    static void Main(string[] args)
    {
        if (args.Length >= 4 && args[0] == "--steam") { SteamRede.Rodar(args); return; } // o segundo processo, que fala com a Steam
        Console.Title = "RE4 Coop v" + Versao;
        Console.WriteLine("=== RE4 Coop (v" + Versao + T(", 2 jogadores, Steam ou IP", ", 2 players, Steam or IP") + ") ===\n");
        try
        {
            // v92: abre a porta antes de instalar. Com outro RE4Coop aberto, avisa e nao troca os scripts por baixo dele
            UdpClient udp;
            try { udp = new UdpClient(Porta); }
            catch (SocketException e)
            {
                if (e.SocketErrorCode == SocketError.AddressAlreadyInUse || e.SocketErrorCode == SocketError.AccessDenied)
                {
                    Fim("RE4 Coop is already open in another window. Close it and open this one again. Nothing was changed.\n" +
                        "O RE4 Coop ja esta aberto em outra janela. Feche a outra e abra esta de novo. Nada foi mudado.");
                    return;
                }
                throw;
            }
            string jogo = AcharJogo();
            if (jogo == null)
            {
                Console.WriteLine("RE4 not found. Paste the game folder path (where re4.exe is):\nNao achei o RE4. Cole o caminho da pasta do jogo (onde fica o re4.exe):");
                jogo = (Console.ReadLine() ?? "").Trim().Trim('"');
                if (!File.Exists(Path.Combine(jogo, "re4.exe"))) { Fim("re4.exe not found in that folder. / re4.exe nao encontrado nessa pasta."); return; }
                Lembrar(jogo);
            }
            LerIdioma(jogo);
            Console.WriteLine(T("Pasta do jogo: ", "Game folder: ") + jogo);
            foreach (string o in outras) Console.WriteLine(T("  (ha outra copia do RE4 em ", "  (there is another copy of RE4 in ") + o + ")");
            Instalar(jogo);
            Diagnostico.Iniciar(Versao, MeusIps);

            // v34: a conexao agora e escolhida no menu dentro do jogo (Hospedar / Entrar).
            // Ainda aceita o IP na linha de comando, como antes.
            string ip = args.Length > 0 ? args[0] : null;
            while (jogo != null)
            {
                jogo = Ponte(jogo, ip, udp);
                if (jogo == null) break;
                // tecla I: o jogo aberto e de outra pasta, e o jogador pediu o mod nela
                ip = null;
                Lembrar(jogo);
                LerIdioma(jogo);
                Instalar(jogo);
            }
        }
        catch (UnauthorizedAccessException e)
        {
            Fim(T("O Windows nao deixou gravar na pasta do jogo: ", "Windows did not let this program write to the game folder: ") + e.Message + "\n" +
                T("Feche o jogo e tente de novo. Se continuar, veja se o antivirus ou o \"Acesso controlado a pastas\" do Windows bloqueou o RE4Coop.",
                  "Close the game and try again. If it keeps happening, check whether your antivirus or Windows \"Controlled folder access\" blocked RE4Coop."));
        }
        catch (Exception e) { Fim(T("Erro: ", "Error: ") + e.Message); }
    }

    static void Fim(string msg)
    {
        Console.WriteLine("\n" + msg + "\n" + T("Aperte Enter para sair.", "Press Enter to exit."));
        Console.ReadLine();
    }

    // v92: a pasta que o jogador colou fica guardada, para nao perguntar toda vez
    static string ArqPasta() { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"RE4Coop\pasta_do_jogo.txt"); }
    static void Lembrar(string jogo)
    {
        try { Directory.CreateDirectory(Path.GetDirectoryName(ArqPasta())); File.WriteAllText(ArqPasta(), jogo); } catch { }
    }
    // v92: a Steam instalada fora do lugar comum (o proprio Windows sabe onde)
    static string SteamInstalada()
    {
        try { return ((Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) as string) ?? "").Replace('/', '\\'); }
        catch { return ""; }
    }

    static readonly List<string> outras = new List<string>(); // v103: outras copias do jogo achadas neste PC
    static string AcharJogo()
    {
        // v103: com o jogo ja aberto, a pasta certa e a dele
        int pid; DateTime desde;
        string aberta = Diagnostico.PastaAberta(out pid, out desde);
        if (!string.IsNullOrEmpty(aberta) && File.Exists(Path.Combine(aberta, "re4.exe"))) return aberta;
        try
        {
            string g = File.Exists(ArqPasta()) ? File.ReadAllText(ArqPasta()).Trim() : "";
            if (g.Length > 0 && File.Exists(Path.Combine(g, "re4.exe"))) return g;
        }
        catch { }
        var libs = new List<string>();
        foreach (string steam in new[] {
            SteamInstalada(), @"C:\Program Files (x86)\Steam", @"C:\Program Files\Steam" })
        {
            if (steam.Length == 0) continue;
            string vdf = Path.Combine(steam, @"steamapps\libraryfolders.vdf");
            if (!File.Exists(vdf)) continue;
            libs.Add(steam);
            foreach (Match m in Regex.Matches(File.ReadAllText(vdf), "\"path\"\\s+\"([^\"]+)\""))
                libs.Add(m.Groups[1].Value.Replace(@"\\", @"\"));
        }
        foreach (DriveInfo d in DriveInfo.GetDrives())
            if (d.DriveType == DriveType.Fixed) libs.Add(Path.Combine(d.Name, "SteamLibrary"));
        // v103: antes valia a primeira pasta com um re4.exe, que podia ser sobra de uma instalacao antiga. Agora vem primeiro a
        // biblioteca onde a Steam diz que o jogo esta instalado (appmanifest_2050650.acf)
        return Escolher(libs);
    }
    static string Escolher(List<string> libs)
    {
        string achei = null;
        for (int volta = 0; volta < 2; volta++)
            foreach (string lib in libs)
            {
                string p = Path.Combine(lib, @"steamapps\common\" + Pasta);
                if (volta == 0 && !File.Exists(Path.Combine(lib, @"steamapps\appmanifest_2050650.acf"))) continue;
                if (!File.Exists(Path.Combine(p, "re4.exe"))) continue;
                if (achei == null) achei = p;
                else if (!Diagnostico.MesmaPasta(achei, p) && !outras.Exists(delegate(string o) { return Diagnostico.MesmaPasta(o, p); })) outras.Add(p);
            }
        return achei;
    }

    static byte[] Recurso(string nome)
    {
        using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream(nome))
        using (var ms = new MemoryStream()) { s.CopyTo(ms); return ms.ToArray(); }
    }

    static void Instalar(string jogo)
    {
        string dll = Path.Combine(jogo, "dinput8.dll");
        if (File.Exists(dll) && new FileInfo(dll).Length > 0)
        {
            // v103: diz se e o mesmo testado com o mod. Nunca troca sozinho: so quando o jogador aperta T
            Diagnostico.VerRefw(dll, Recurso("dinput8.dll"));
            if (Diagnostico.RefwTestado) Console.WriteLine(T("REFramework ja instalado (o mesmo testado com este mod).", "REFramework already installed (the one tested with this mod)."));
            else if (Diagnostico.RefwEstranho) Console.WriteLine(T("ATENCAO: o dinput8.dll da pasta do jogo nao e o REFramework, e sem ele o mod nao roda.\n  Com o jogo fechado, aperte T nesta janela para trocar (o atual fica guardado).",
                "WARNING: the dinput8.dll in the game folder is not REFramework, and the mod can't run without it.\n  With the game closed, press T in this window to swap it (the current one is kept)."));
            else Console.WriteLine(T("REFramework ja instalado, mas de outra versao, diferente da testada com este mod.\n  Se o F10 nao abrir ou algo falhar, feche o jogo e aperte T nesta janela para trocar (o atual fica guardado).",
                "REFramework already installed, but a different version from the one tested with this mod.\n  If F10 doesn't open or something fails, close the game and press T in this window to swap it (the current one is kept)."));
        }
        else
        {
            File.WriteAllBytes(dll, Recurso("dinput8.dll"));
            Diagnostico.RefwTestado = true; Diagnostico.RefwEstranho = false;
            Console.WriteLine(T("REFramework instalado.", "REFramework installed."));
        }
        string auto = Path.Combine(jogo, @"reframework\autorun");
        Directory.CreateDirectory(auto);
        // o mod Multiplayer RE4R briga com este: se estiver instalado, guarda num backup
        string plug = Path.Combine(jogo, @"reframework\plugins\Re4-Co-op.dll");
        if (File.Exists(plug))
        {
            string bk = Path.Combine(jogo, @"reframework\backup_multiplayer_re4r");
            Directory.CreateDirectory(bk);
            foreach (string f in new[] { "data.lua", "logic.lua", "module.lua", "runtime.lua", "shared.lua", "sub 1.lua", "system.lua" })
            {
                string p = Path.Combine(auto, f);
                if (!File.Exists(p)) continue;
                string d = Path.Combine(bk, f);
                if (File.Exists(d)) File.Delete(d);
                File.Move(p, d);
            }
            string dp = Path.Combine(bk, "Re4-Co-op.dll");
            if (File.Exists(dp)) File.Delete(dp);
            File.Move(plug, dp);
            Console.WriteLine(T("Mod Multiplayer RE4R guardado em reframework\\backup_multiplayer_re4r (para voltar, mova os arquivos de volta).", "Multiplayer RE4R mod moved to reframework\\backup_multiplayer_re4r (to undo, move the files back)."));
        }
        // v74: sobras da versao de 4 a 8 jogadores (RE4Coop-Multi). Paradas aqui, mas rodando a toa todo quadro.
        // O RE4Coop-Multi poe de novo quando for aberto.
        try { foreach (string f in Directory.GetFiles(auto, "coop_clone_j*.lua")) File.Delete(f); } catch { }
        try { File.Delete(Path.Combine(auto, Medidor)); } catch { } // o medidor comeca sempre desligado
        // scripts do proprio mod que nao sao desta versao: continuariam rodando junto. So estes nomes, nunca os de outro mod. Nada se
        // perde: vao para reframework\coop_guardados, e a versao que usa um deles poe de novo quando e aberta.
        int sobras = 0;
        foreach (string f in new[] { "coop_corrida.lua", "coop_clone_multi.lua", "coop_lobby.lua", "coop_teste.lua", "coop_dev.lua", "coop_dev_arm.lua" })
        {
            try
            {
                string p = Path.Combine(auto, f);
                if (!File.Exists(p)) continue;
                string bk = Path.Combine(jogo, @"reframework\coop_guardados");
                Directory.CreateDirectory(bk);
                string d = Path.Combine(bk, f);
                if (File.Exists(d)) File.Delete(d);
                File.Move(p, d); sobras++;
            }
            catch { }
        }
        if (sobras > 0) Console.WriteLine(sobras + T(" scripts de outras versoes sairam de cena (guardados em reframework\\coop_guardados).", " scripts from other versions were taken out (kept in reframework\\coop_guardados)."));
        File.WriteAllBytes(Path.Combine(auto, "posicao.lua"), Recurso("posicao.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_clone3.lua"), Recurso("coop_clone3.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_inimigos.lua"), Recurso("coop_inimigos.lua"));
        // v109: a segunda fase dos inimigos igual nos dois jogos
        File.WriteAllBytes(Path.Combine(auto, "coop_fases.lua"), Recurso("coop_fases.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_spawns.lua"), Recurso("coop_spawns.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_flags.lua"), Recurso("coop_flags.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_menu.lua"), Recurso("coop_menu.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_itens.lua"), Recurso("coop_itens.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_portas.lua"), Recurso("coop_portas.lua"));
        // v54: sons do parceiro e granadas
        File.WriteAllBytes(Path.Combine(auto, "coop_som.lua"), Recurso("coop_som.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_granadas.lua"), Recurso("coop_granadas.lua"));
        // v56: nome em cima do parceiro (placa) e as fontes dela; sem as fontes fica com a fonte padrao
        File.WriteAllBytes(Path.Combine(auto, "coop_placa.lua"), Recurso("coop_placa.lua"));
        // v58: puxar o parceiro travado (F5)
        File.WriteAllBytes(Path.Combine(auto, "coop_puxar.lua"), Recurso("coop_puxar.lua"));
        // v59: armadilhas de urso e bombas de laser iguais nos dois jogos
        File.WriteAllBytes(Path.Combine(auto, "coop_armadilhas.lua"), Recurso("coop_armadilhas.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_animais.lua"), Recurso("coop_animais.lua"));
        // v63: troca de personagem no meio do jogo
        File.WriteAllBytes(Path.Combine(auto, "coop_troca.lua"), Recurso("coop_troca.lua"));
        // v68: voo para sair do limbo (so funciona no host)
        File.WriteAllBytes(Path.Combine(auto, "coop_voo.lua"), Recurso("coop_voo.lua"));
        // v81: voltar sozinho do limbo, cutscenes em dupla e os textos em outros idiomas
        File.WriteAllBytes(Path.Combine(auto, "coop_limbo.lua"), Recurso("coop_limbo.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_cutscene.lua"), Recurso("coop_cutscene.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_aleatorio.lua"), Recurso("coop_aleatorio.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_armas.lua"), Recurso("coop_armas.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_itens_aleatorios.lua"), Recurso("coop_itens_aleatorios.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_partilha.lua"), Recurso("coop_partilha.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_fogo_amigo.lua"), Recurso("coop_fogo_amigo.lua"));
        File.WriteAllBytes(Path.Combine(auto, "coop_reviver.lua"), Recurso("coop_reviver.lua"));
        // v111: seeds iguais em jogo novo, pecas do mod que ninguem usa mais, elevadores e manivelas, e o Verdugo
        foreach (string f in new[] { "coop_0_semente.lua", "coop_0_pecas.lua", "coop_mundo.lua", "coop_verdugo.lua",
            // v112: parede, bondinho e relogio; jogo sem pausa; movimentos de cada personagem
            "coop_mundo2.lua", "coop_online.lua", "coop_movimentos.lua" }) File.WriteAllBytes(Path.Combine(auto, f), Recurso(f));
        File.WriteAllBytes(Path.Combine(auto, "coop_idiomas.lua"), Recurso("coop_idiomas.lua"));
        try
        {
            string fontes = Path.Combine(jogo, @"reframework\fonts");
            Directory.CreateDirectory(fontes);
            string win = Environment.GetFolderPath(Environment.SpecialFolder.Fonts);
            foreach (var par in new[] { new[] { "segoeuib.ttf", "coop_placa_b.ttf" }, new[] { "seguisb.ttf", "coop_placa_sb.ttf" } })
            {
                string de = Path.Combine(win, par[0]), para = Path.Combine(fontes, par[1]);
                if (File.Exists(de) && !File.Exists(para)) File.Copy(de, para);
            }
        }
        catch (Exception e) { Console.WriteLine(T("Fontes da placa nao copiadas (fica com a fonte padrao): ", "Name tag fonts not copied (using the default font): ") + e.Message); }
        Directory.CreateDirectory(Path.Combine(jogo, @"reframework\data\coop"));
        // v103: sinal de vida de outra sessao nao conta
        try { File.Delete(Path.Combine(jogo, @"reframework\data\coop\vivo.json")); } catch { }
        Diagnostico.Jogo = jogo;
        Diagnostico.Instalado = DateTime.Now;
        Console.WriteLine(T("Script do co-op instalado.", "Co-op scripts installed."));
        Diagnostico.Anotar("aberto v" + Versao + (Diagnostico.RefwTestado ? "" : Diagnostico.RefwEstranho ? " | dinput8.dll nao e o REFramework" : " | outro REFramework"));
    }

    // v103: tecla T. Guarda o dinput8.dll atual em reframework\backup_refw e poe o testado com este mod
    static void TrocarRefw(string jogo)
    {
        string dll = Path.Combine(jogo, "dinput8.dll");
        bool tem = File.Exists(dll);
        if (tem && Diagnostico.RefwTestado) return; // nada a trocar
        if (Diagnostico.JogoAberto) { Console.WriteLine(T("Feche o RE4 primeiro e aperte T de novo.", "Close RE4 first, then press T again.")); return; }
        string guardado = null;
        try
        {
            byte[] novo = Recurso("dinput8.dll");
            if (tem)
            {
                string bk = Path.Combine(jogo, @"reframework\backup_refw");
                Directory.CreateDirectory(bk);
                guardado = Path.Combine(bk, "dinput8_" + DateTime.Now.ToString("yyyyMMdd_HHmmss") + ".dll");
                File.Move(dll, guardado);
            }
            File.WriteAllBytes(dll, novo);
            Diagnostico.RefwTestado = true; Diagnostico.RefwEstranho = false;
            Console.WriteLine(T("REFramework testado instalado. Abra o jogo.", "Tested REFramework installed. Start the game.")
                + (guardado != null ? T(" O anterior ficou em ", " The previous one is in ") + guardado : ""));
            Diagnostico.Anotar("trocou o REFramework");
        }
        catch (Exception e)
        {
            try { if (guardado != null && File.Exists(guardado)) { File.Delete(dll); File.Move(guardado, dll); } } catch { }
            Console.WriteLine(T("Nao deu para trocar, ficou como estava: ", "Could not swap it, left as it was: ") + e.Message);
        }
    }

    // tecla M: liga ou desliga o medidor (quanto cada script gasta). Desligado, ele nem existe na pasta do jogo.
    const string Medidor = "coop_0_medidor.lua"; // o nome faz ele abrir antes dos outros scripts do mod
    static void LigarMedidor(string jogo)
    {
        try
        {
            string p = Path.Combine(jogo, @"reframework\autorun\" + Medidor);
            bool tem = File.Exists(p);
            if (tem) File.Delete(p); else File.WriteAllBytes(p, Recurso("coop_0_medidor.lua"));
            Console.WriteLine(tem ? T("Medidor desligado. No REFramework do jogo, clique em Reset scripts.", "Meter off. In the game's REFramework menu, click Reset scripts.")
                : T("Medidor ligado. No REFramework do jogo, clique em Reset scripts. Ele mostra na tela o que mais pesa.", "Meter on. In the game's REFramework menu, click Reset scripts. It shows on screen what costs the most."));
        }
        catch (Exception e) { Console.WriteLine(T("Nao deu para mudar o medidor: ", "Could not change the meter: ") + e.Message); }
    }

    static char Tecla()
    {
        try { if (Console.KeyAvailable) return char.ToUpperInvariant(Console.ReadKey(true).KeyChar); } catch { }
        return '\0';
    }

    // IPs deste PC; o do Radmin (comeca com 26.) vem primeiro
    static string MeusIps()
    {
        var radmin = new List<string>();
        var outros = new List<string>();
        try
        {
            foreach (var ni in System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces())
            {
                if (ni.OperationalStatus != System.Net.NetworkInformation.OperationalStatus.Up) continue;
                foreach (var ua in ni.GetIPProperties().UnicastAddresses)
                {
                    if (ua.Address.AddressFamily != AddressFamily.InterNetwork) continue;
                    string s = ua.Address.ToString();
                    if (s.StartsWith("127.")) continue;
                    if (s.StartsWith("26.")) radmin.Add(s); else outros.Add(s);
                }
            }
        }
        catch { }
        radmin.AddRange(outros);
        return string.Join(", ", radmin.ToArray());
    }

    // v57: JSON sem espacos fora das aspas (o texto dentro das aspas fica igual)
    static byte[] Compacto(byte[] a)
    {
        var o = new byte[a.Length];
        int n = 0;
        bool aspas = false, escape = false;
        foreach (byte x in a)
        {
            if (aspas)
            {
                o[n++] = x;
                if (escape) escape = false;
                else if (x == (byte)'\\') escape = true;
                else if (x == (byte)'"') aspas = false;
            }
            else
            {
                if (x == (byte)' ' || x == (byte)'\t' || x == (byte)'\r' || x == (byte)'\n') continue;
                if (x == (byte)'"') aspas = true;
                o[n++] = x;
            }
        }
        var r = new byte[n];
        Array.Copy(o, r, n);
        return r;
    }

    // v65: le o arquivo deixando o jogo gravar ao mesmo tempo (File.ReadAllBytes impedia o jogo de abrir para gravar)
    public static byte[] LerSemTrancar(string p)
    {
        using (var fs = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
        {
            var buf = new byte[fs.Length];
            int n = 0;
            while (n < buf.Length) { int r = fs.Read(buf, n, buf.Length - n); if (r <= 0) break; n += r; }
            if (n != buf.Length) Array.Resize(ref buf, n);
            return buf;
        }
    }

    static bool Igual(byte[] a, byte[] b)
    {
        if (a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
        return true;
    }

    static bool ponteLigada;
    // roda ate a janela fechar; so volta (com a outra pasta) quando o jogador aperta I
    static string Ponte(string jogo, string ip, UdpClient udp)
    {
        string data = Path.Combine(jogo, @"reframework\data\coop");
        string local = Path.Combine(data, "local.json");
        string remote = Path.Combine(data, "remote.json");

        string pingArq = Path.Combine(data, "ping.json");
        try { timeBeginPeriod(1); } catch { }
        SemSelecaoRapida();
        try { udp.Client.IOControl(-1744830452, new byte[] { 0 }, null); } catch { }
        string conexao = Path.Combine(data, "conexao.json");
        string statusArq = Path.Combine(data, "status.json");
        string modo = "parado";
        string pedidoAntes = "";
        try { File.Delete(conexao); } catch { }
        // v85: o ultimo pacote da sessao passada nao pode parecer um parceiro conectado
        try { File.Delete(remote); File.Delete(Path.Combine(data, "remote_n.json")); } catch { }
        try { File.Delete(Path.Combine(data, "steam_pedido.json")); File.Delete(Path.Combine(data, "steam.json")); File.Delete(Path.Combine(data, "steam_fotos.json")); } catch { }
        Canal.Abrir(data); // v108: os dados vao e vem por dois arquivos que ficam abertos; os .json sao a reserva
        // v94: sem parceiro ainda, deixa os dois arquivos vazios mas validos. Sem eles o log do REFramework ganhava milhares de linhas de erro
        Receptor.Esvaziar(remote);
        long env = 0, envAntes = 0, volta = 0, recAntes = 0;
        long statusN = Environment.TickCount & 0x7FFFFFFF; // v81: muda a cada gravacao; parado = este programa fechou (o menu avisa)
        if (!ponteLigada) { ponteLigada = true; Receptor.Iniciar(udp, null, remote); }
        else { Receptor.remote = remote; Receptor.Hospedando = false; Receptor.destino = null; }
        Receptor.Zerar();
        if (ip != null) { Receptor.destino = new IPEndPoint(IPAddress.Parse(ip), Porta); modo = "entrar"; }

        string meusIps = Diagnostico.MeusIps, ipsDitos = meusIps;
        Console.WriteLine(T("\nPonte ligada na porta UDP ", "\nBridge running on UDP port ") + Porta + T(". Seus IPs: ", ". Your IPs: ") + meusIps);
        Console.WriteLine(T("No jogo, aperte F10 para abrir o menu do co-op (Hospedar ou Entrar).", "In the game, press F10 to open the co-op menu (Host or Join)."));
        Console.WriteLine(T("Deixe esta janela aberta enquanto joga. Feche para parar.\n", "Keep this window open while you play. Close it to stop.\n"));
        Console.WriteLine(T("Tecla M: liga ou desliga o medidor de peso do mod.\n", "M key: turns the mod cost meter on or off.\n"));
        // v53: o laco roda por tempo (antes contava voltas de 25 ms) e manda o pacote assim que o jogo grava um novo
        var relogioPonte = System.Diagnostics.Stopwatch.StartNew();
        long ultStatus = -100000, ultPing = -100000, ultConsole = 0, ultEnvio = -100000;
        byte[] ultimoEnviado = null, doCanal = null;
        long marcaLocal = 0, ultCabeca = -100000, ultSteam = -100000;
        while (true)
        {
            long agora = relogioPonte.ElapsedMilliseconds;
            // conexao pela Steam (Steam.cs): convites, sala e o parceiro que chegou por ela
            if (agora - ultSteam >= 100)
            {
                ultSteam = agora;
                string ms = null;
                try { ms = SteamPonte.Passo(jogo, data, Porta); } catch (Exception e) { Diagnostico.Anotar("Steam: " + e.GetType().Name + " " + e.Message); }
                // o pedido antigo do menu ja nao vale: apagado, o mesmo botao funciona de novo depois
                if (ms != null) { modo = ms; pedidoAntes = ""; try { File.Delete(conexao); } catch { } ultStatus = -100000; }
            }
            // pedido do menu do jogo: {"modo":"hospedar"} ou {"modo":"entrar","ip":"26.x.x.x"} ou {"modo":"parar"}
            if (agora - ultStatus >= 500)
            {
                ultStatus = agora;
                char tecla = Tecla();
                if (tecla == 'T') TrocarRefw(jogo);
                if (tecla == 'M') LigarMedidor(jogo);
                string outra = Diagnostico.OutraPasta;
                if (tecla == 'I' && outra.Length > 0 && File.Exists(Path.Combine(outra, "re4.exe"))) return outra;
                meusIps = Diagnostico.MeusIps;
                if (meusIps != ipsDitos) { ipsDitos = meusIps; Console.WriteLine(T("Seus IPs: ", "Your IPs: ") + meusIps); }
                Receptor.MandarInfo(Versao, Diagnostico.Sinais());
                Diagnostico.Calcular(modo);
                Diagnostico.Mostrar(modo);
                try
                {
                    string p = File.Exists(conexao) ? File.ReadAllText(conexao) : "";
                    if (p != pedidoAntes && p.Length > 0)
                    {
                        pedidoAntes = p;
                        Match mm = Regex.Match(p, "\"modo\"\\s*:\\s*\"(\\w+)\"");
                        Match mi = Regex.Match(p, "\"ip\"\\s*:\\s*\"([0-9.]+)\"");
                        string novo = mm.Success ? mm.Groups[1].Value : "";
                        if (novo == "hospedar" || novo == "parar" || (novo == "entrar" && mi.Success)) SteamPonte.Parar();
                        if (novo == "hospedar") { Receptor.Hospedando = true; Receptor.destino = null; Receptor.Zerar(); modo = "hospedar"; Console.WriteLine(T("Hospedando: esperando o parceiro entrar.", "Hosting: waiting for your partner to join.")); }
                        else if (novo == "entrar" && mi.Success)
                        {
                            IPAddress a;
                            if (IPAddress.TryParse(mi.Groups[1].Value, out a))
                            {
                                Receptor.Hospedando = false; Receptor.Zerar(); Receptor.destino = new IPEndPoint(a, Porta); modo = "entrar";
                                Console.WriteLine(T("Entrando no jogo de ", "Joining the game at ") + a);
                            }
                        }
                        else if (novo == "parar") { Receptor.Hospedando = false; Receptor.destino = null; Receptor.Zerar(); modo = "parado"; Console.WriteLine(T("Desconectado.", "Disconnected.")); }
                    }
                    // botao "Copiar" do menu: copia o IP para a area de transferencia do Windows
                    string copiarArq = Path.Combine(data, "copiar.json");
                    if (File.Exists(copiarArq))
                    {
                        string cj = File.ReadAllText(copiarArq);
                        File.Delete(copiarArq);
                        Match mc = Regex.Match(cj, "\"ip\"\\s*:\\s*\"([0-9.]+)\"");
                        if (mc.Success)
                        {
                            string txt = mc.Groups[1].Value;
                            var th = new Thread(() => { try { System.Windows.Forms.Clipboard.SetText(txt); } catch { } });
                            th.SetApartmentState(ApartmentState.STA);
                            th.Start();
                            th.Join(1000);
                            Console.WriteLine(T("IP copiado: ", "IP copied: ") + txt);
                        }
                    }
                    var d = Receptor.destino;
                    // v80: inteiro de uma vez (os chefes leem quem hospeda daqui)
                    byte[] stb = System.Text.Encoding.UTF8.GetBytes("{\"n\":" + (++statusN) + ",\"versao\":" + Versao + ",\"modo\":\"" + modo + "\",\"parceiro\":\"" + (d != null ? d.Address.ToString() : "") + "\",\"meus_ips\":\"" + meusIps + "\"" + Diagnostico.Campos() + "}");
                    Canal.Status(stb);
                    Disco.Depois(statusArq, stb);
                }
                catch { }
            }
            // v108: o pacote do jogo pelo canal, na hora em que ele escreve
            byte[] novoCanal = Canal.Ler();
            if (novoCanal != null) doCanal = novoCanal;
            if (agora - ultCabeca >= 100) { ultCabeca = agora; Canal.Cabeca(); }
            try
            {
                var d = Receptor.destino;
                if (d != null && novoCanal != null)
                {
                    Receptor.Enviar(Compacto(novoCanal));
                    env++;
                    ultimoEnviado = novoCanal; ultEnvio = agora;
                }
                else if (d != null && doCanal != null && (Canal.PacoteHa() < 60 || File.GetLastWriteTimeUtc(local) <= Canal.PacoteUtc))
                {
                    // o jogo parou de escrever (carregando): repete o ultimo a cada 100 ms, com as mesmas regras do arquivo
                    if (agora - ultEnvio >= 100 && Diagnostico.JogoAberto && (DateTime.UtcNow - Canal.PacoteUtc).TotalSeconds < 60)
                    {
                        Receptor.Enviar(Compacto(doCanal));
                        env++;
                        ultimoEnviado = doCanal; ultEnvio = agora;
                    }
                }
                else if (d != null)
                {
                    // v65: so abre o local.json quando o jogo gravou de novo (antes abria uns 250 vezes por segundo e
                    // disputava o arquivo com o jogo, que ficava esperando 20 a 60 ms para gravar), e abre sem trancar
                    var fi = new FileInfo(local);
                    long marca = fi.Exists ? (fi.LastWriteTimeUtc.Ticks ^ fi.Length) : 0;
                    byte[] b = null;
                    // jogo fechado ou parado ha mais de 1 min (carregando demora menos): para de repetir o pacote velho (o parceiro via "Conectado")
                    bool recente = fi.Exists && (DateTime.UtcNow - fi.LastWriteTimeUtc).TotalSeconds < 60;
                    // v103: jogo fechado para na hora (o ultimo pacote ia por mais 1 min, e o parceiro via "Conectado")
                    if (!Diagnostico.JogoAberto) recente = false;
                    if (recente && (marca != marcaLocal || agora - ultEnvio >= 100))
                    {
                        b = LerSemTrancar(local);
                        marcaLocal = marca;
                        // pela metade (o jogo ainda gravando): tenta de novo na proxima volta
                        if (b.Length <= 12 || b[b.Length - 1] != (byte)'}') { marcaLocal = 0; b = null; }
                    }
                    // v53: manda so quando o pacote mudou (o jogo grava uns 30 por segundo), e repete a cada 100 ms mesmo parado
                    if (b != null && (ultimoEnviado == null || agora - ultEnvio >= 100 || !Igual(b, ultimoEnviado)))
                    {
                        // v57: tira os espacos e quebras de linha do JSON antes de mandar (o arquivo vem com recuo e
                        // 60% dele era espaco). O pacote cai de ~14 KB para ~6 KB e para de encher a internet de quem envia.
                        byte[] c = Compacto(b);
                        Receptor.Enviar(c);
                        env++;
                        ultimoEnviado = b;
                        ultEnvio = agora;
                    }
                }
            }
            catch { }
            volta++;
            if (agora - ultPing >= 250)
            {
                ultPing = agora;
                Receptor.MandarPing();
                // v79: inteiro de uma vez (o jogo as vezes lia o ping.json vazio)
                byte[] pib = System.Text.Encoding.ASCII.GetBytes(Receptor.Json());
                Canal.Ping(pib);
                if (!Canal.JogoUsa()) Disco.Depois(pingArq, pib);
            }
            if (agora - ultConsole >= 5000)
            {
                ultConsole = agora;
                long rec = Receptor.Rec;
                if (rec == recAntes && env == envAntes) continue; // v103: sem trafego, o aviso do que falta fica na tela
                envAntes = env;
                Console.WriteLine(T("enviados: ", "sent: ") + env + T("  recebidos: ", "  received: ") + rec + "  (" + (rec - recAntes) / 5 + "/s)  ping: " + Receptor.PingTexto());
                recAntes = rec;
            }
            Thread.Sleep(1); // v74: era 4 (que na pratica virava ~15 ms)
        }
    }
}
