using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32;

// RE4Coop-Uninstall: tira o RE4 Coop (Multiplayer Mod - Resident Evil 4) do PC, em qualquer versao: 2 jogadores, 4 jogadores e sem exe.
// Regras:
//  - so apaga o que da para reconhecer como deste mod; o que nao reconhece fica e aparece no fim
//  - mostra tudo antes e so comeca com a confirmacao da pessoa
//  - nao abre, nao le e nao toca em saves (ficam na pasta da Steam) nem nos arquivos do jogo
//  - nao usa internet e nao grava registro nenhum do que fez
class Desinstalar
{
    // ---------- o que e do mod ----------
    // dinput8.dll que vem dentro do RE4Coop (REFramework nightly 01474), igual em todas as versoes
    public static readonly List<string> DllsNossos = new List<string> { "605F8AC29AAE51686626062502355369E9801D6A8DC1637775EF0DAEE369A4BF" };
    static readonly Regex NomeScript = new Regex(@"^!?coop_[^\\/]*\.lua(\.bak)?$|^posicao\.lua(\.bak)?$|^explorar_(leon|prefabs)\.lua$", RegexOptions.IgnoreCase);
    static readonly Regex MarcaScript = new Regex(@"RE4 ?Coop|coop/[a-z0-9_]+\.json|coop_(versao|tr|papel|estado|menu|cfg|parceiro|host|dev)\b", RegexOptions.IgnoreCase);
    static readonly Regex ScriptConhecido = new Regex(@"^(posicao|coop_(aleatorio|animais|armadilhas|armas|clone|clone2|clone3|clone_multi|clone_j\d+|corrida|cutscene|dev|dev_arm|flags|fogo_amigo|granadas|idiomas|inimigos|itens|itens_aleatorios|limbo|menu|partilha|placa|portas|puxar|reviver|som|spawns|teste|troca|voo))\.lua$", RegexOptions.IgnoreCase);
    static readonly Regex PastaDados = new Regex(@"^coop(_hd_antigo|_recriada_\d+)?$", RegexOptions.IgnoreCase);
    static readonly Regex ArqDados = new Regex(@"\.(json|txt|lua|tmp|bak|ttf)$", RegexOptions.IgnoreCase);
    static readonly string[] Fontes = { "coop_placa_b.ttf", "coop_placa_sb.ttf" };
    // o que o REFramework cria sozinho ao lado do re4.exe
    static readonly string[] ArqRefw = { "re2_framework_log.txt", "re2_framework_log.prev.txt", "re2_fw_config.txt", "ref_ui.ini", "ref_dropdown_status.ini",
        "reframework_crash.dmp", "reframework_accessed_files.txt", "reframework_loose_files.txt", "reframework_faulty_files.txt", "reframework_sdk_log.txt" };
    // mod Multiplayer RE4R, que o RE4Coop guarda num backup ao instalar
    static readonly string[] DoOutroMod = { "data.lua", "logic.lua", "module.lua", "runtime.lua", "shared.lua", "sub 1.lua", "system.lua" };
    const string PluginOutroMod = "Re4-Co-op.dll";
    static readonly Regex JanelaNossa = new Regex(@"^\[Window\]\[(RE4 Coop[^\]]*|Resident Evil 4 Co-op)\]", RegexOptions.IgnoreCase);
    static readonly Regex ExeNosso = new Regex(@"(^|[\\/])re4coop[^\\/]*\.exe$", RegexOptions.IgnoreCase);
    static readonly Regex ValorNosso = new Regex(@"(^|\\)re4coop[^\\]*\.exe(\.FriendlyAppName|\.ApplicationCompany)?$", RegexOptions.IgnoreCase);
    static readonly Regex PastaNossa = new Regex(@"^re4 ?coop", RegexOptions.IgnoreCase);
    const string PastaJogo = "RESIDENT EVIL 4  BIOHAZARD RE4";

    // ---------- lugares do PC (os testes trocam por pastas de mentira) ----------
    public static string LocalApp = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    public static string AreaTrabalho = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
    public static string Downloads = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads");
    public static string Eu = System.Reflection.Assembly.GetExecutingAssembly().Location;
    public static Func<List<string>> Bibliotecas = BibliotecasSteam;
    public static Func<List<string>> Raizes = DiscosFixos;
    public static Func<string> Aberto = ProgramaAberto;
    public static bool Windows = true;   // Registro e firewall
    public static bool? PtSistema;

    // ---------- textos ----------
    static bool En = true;
    static string T(string pt, string en) { return En ? en : pt; }
    static void Diz(string s) { Console.WriteLine(Cabe(s)); }
    // janela sem os acentos: escreve sem eles, em vez de "?"
    static string Cabe(string s)
    {
        try { var e = Console.OutputEncoding; if (e.GetString(e.GetBytes(s)) == s) return s; } catch { }
        var o = new StringBuilder();
        foreach (char c in s.Normalize(NormalizationForm.FormD))
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark) o.Append(c);
        return o.ToString();
    }
    static string Pergunta(string s)
    {
        Console.Write(Cabe(s));
        string r = Console.ReadLine();
        return r == null ? "" : r.Trim().Trim('"');
    }
    static bool Sim(string r) { r = r.ToUpperInvariant(); return r == "S" || r == "SIM" || r == "Y" || r == "YES"; }
    static bool Tudo(string r) { r = r.ToUpperInvariant(); return r == "TUDO" || r == "ALL"; }
    static int Fim(string s, int cod)
    {
        Diz("\n" + s);
        Pergunta(T("\nAperte Enter para sair.", "\nPress Enter to exit."));
        return cod;
    }

    // mesma regra do programa (idioma escolhido no menu do jogo); sem o menu.json, vale o idioma do Windows
    static void LerIdioma(List<string> jogos)
    {
        En = PtSistema.HasValue ? !PtSistema.Value : CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "pt";
        foreach (string j in jogos)
        {
            string p = J(j, "reframework", "data", "coop", "menu.json");
            try
            {
                if (!File.Exists(p)) continue;
                Match m = Regex.Match(File.ReadAllText(p), "\"idioma\"\\s*:\\s*\"(\\w+)\"");
                if (m.Success) { En = m.Groups[1].Value != "pt"; return; }
            }
            catch { }
        }
    }

    // ---------- ajudas de arquivo ----------
    static string J(params string[] p) { return Path.Combine(p); }
    static bool Atalho(string p) { try { return (File.GetAttributes(p) & FileAttributes.ReparsePoint) != 0; } catch { return true; } }
    // todos os arquivos de uma pasta, sem entrar em atalhos de pasta (juncoes), que podem levar para fora do jogo
    static List<string> Arquivos(string dir)
    {
        var l = new List<string>();
        if (!Directory.Exists(dir) || Atalho(dir)) return l;
        try
        {
            foreach (string f in Directory.GetFiles(dir)) l.Add(f);
            foreach (string d in Directory.GetDirectories(dir)) { if (Atalho(d)) l.Add(d); else l.AddRange(Arquivos(d)); }
        }
        catch { }
        return l;
    }
    static List<string> Pastas(string dir) // de dentro para fora, com a propria no fim
    {
        var l = new List<string>();
        if (!Directory.Exists(dir) || Atalho(dir)) return l;
        try { foreach (string d in Directory.GetDirectories(dir)) if (!Atalho(d)) l.AddRange(Pastas(d)); } catch { }
        l.Add(dir);
        return l;
    }
    static string Rel(string raiz, string p) { return p.StartsWith(raiz, StringComparison.OrdinalIgnoreCase) ? p.Substring(raiz.Length).TrimStart('\\', '/') : p; }
    static bool Igual(string a, string b)
    {
        try { return string.Equals(Path.GetFullPath(a).TrimEnd('\\', '/'), Path.GetFullPath(b).TrimEnd('\\', '/'), StringComparison.OrdinalIgnoreCase); } catch { return false; }
    }
    static void Junta(List<string> l, string p) { if (!l.Exists(delegate(string x) { return Igual(x, p); })) l.Add(p); }
    static string Sha(string p)
    {
        try { using (var s = SHA256.Create()) using (var f = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) return BitConverter.ToString(s.ComputeHash(f)).Replace("-", ""); }
        catch { return ""; }
    }
    static bool Contem(string p, byte[] marca)
    {
        try
        {
            byte[] b;
            using (var f = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) { b = new byte[f.Length]; int n = 0, k; while (n < b.Length && (k = f.Read(b, n, b.Length - n)) > 0) n += k; }
            for (int i = Array.IndexOf(b, marca[0]); i >= 0 && i <= b.Length - marca.Length; i = Array.IndexOf(b, marca[0], i + 1))
            {
                int j = 1;
                while (j < marca.Length && b[i + j] == marca[j]) j++;
                if (j == marca.Length) return true;
            }
        }
        catch { }
        return false;
    }
    static bool EhRefw(string dll) { return Contem(dll, Encoding.ASCII.GetBytes("REFramework")); }
    static bool ScriptNosso(string p)
    {
        string n = Path.GetFileName(p);
        if (!NomeScript.IsMatch(n)) return false;
        try
        {
            string t = File.ReadAllText(p, Encoding.GetEncoding(28591));
            if (ScriptConhecido.IsMatch(n)) return t.Trim('\0', ' ', '\r', '\n').Length == 0 || t.IndexOf("coop", StringComparison.OrdinalIgnoreCase) >= 0;
            return MarcaScript.IsMatch(t);
        }
        catch { return ScriptConhecido.IsMatch(n); } // preso por outro programa: entra na lista e, se nao sair, aparece no fim
    }

    static readonly List<string> falhas = new List<string>();
    static int apagados;
    static bool Apagar(string p)
    {
        try
        {
            if (!File.Exists(p)) { if (Directory.Exists(p) && Atalho(p)) Directory.Delete(p, false); return true; }
            var a = File.GetAttributes(p);
            if ((a & FileAttributes.ReadOnly) != 0) File.SetAttributes(p, a & ~FileAttributes.ReadOnly);
            File.Delete(p);
            apagados++;
            return true;
        }
        catch (Exception e) { falhas.Add(p + "  (" + e.Message.Trim() + ")"); return false; }
    }
    static bool Vazia(string d) { try { return Directory.Exists(d) && Directory.GetFileSystemEntries(d).Length == 0; } catch { return false; } }
    static void ApagarVazia(string d)
    {
        if (!Vazia(d) || Atalho(d)) return;
        try { File.SetAttributes(d, FileAttributes.Directory); Directory.Delete(d, false); }
        catch (Exception e) { falhas.Add(d + "  (" + e.Message.Trim() + ")"); }
    }

    // ---------- uma pasta do jogo ----------
    public class Plano
    {
        public string jogo;
        public bool antigo;                                                   // pasta RE4_mods_removidos_* do desinstalador antigo
        public List<string> scripts = new List<string>(), dados = new List<string>(), fontes = new List<string>(), backups = new List<string>();
        public List<KeyValuePair<string, string>> devolver = new List<KeyValuePair<string, string>>();
        public string dll = "", dllVolta;                                      // dll: "" nao tem, "nosso", "outro" (outro REFramework), "estranho"
        public List<string> refw = new List<string>();                         // arquivos do REFramework que saem junto com ele
        public List<string> outros = new List<string>();                       // o que e de outros mods
        public List<string> estranhos = new List<string>();                    // nome parecido com o nosso, mas nao da para dizer que e
        public bool ini, tiraRefw;
        public int campanhas;
        public bool TemAlgo { get { return scripts.Count + dados.Count + fontes.Count + backups.Count + devolver.Count > 0 || ini || tiraRefw || dllVolta != null; } }
    }

    public static Plano Varrer(string jogo)
    {
        var p = new Plano { jogo = jogo };
        string refw = J(jogo, "reframework"), dados = J(refw, "data"), bkDll = J(refw, "backup_refw"), bkMod = J(refw, "backup_multiplayer_re4r");
        string dll = J(jogo, "dinput8.dll");
        if (File.Exists(dll)) p.dll = DllsNossos.Contains(Sha(dll)) || new FileInfo(dll).Length == 0 ? "nosso" : EhRefw(dll) ? "outro" : "estranho";

        // backups que o RE4Coop fez do dinput8.dll da pessoa (tecla T): o mais novo que nao seja o nosso volta para o lugar
        if (Directory.Exists(bkDll))
        {
            var l = new List<string>(Directory.GetFiles(bkDll, "dinput8_*.dll"));
            l.Sort(StringComparer.OrdinalIgnoreCase); l.Reverse();
            foreach (string b in l)
            {
                bool nosso = DllsNossos.Contains(Sha(b));
                if (!nosso && p.dllVolta == null && p.dll != "outro" && p.dll != "estranho") { p.dllVolta = b; continue; }
                if (nosso || (p.dll != "estranho" && EhRefw(b))) p.backups.Add(b); // copia nossa, ou REFramework mais velho que o que fica
                else p.estranhos.Add(b);
            }
        }
        // o mod Multiplayer RE4R volta para onde estava, sem passar por cima de nada
        if (Directory.Exists(bkMod))
        {
            var par = new List<KeyValuePair<string, string>>();
            foreach (string f in DoOutroMod) par.Add(new KeyValuePair<string, string>(J(bkMod, f), J(refw, "autorun", f)));
            par.Add(new KeyValuePair<string, string>(J(bkMod, PluginOutroMod), J(refw, "plugins", PluginOutroMod)));
            foreach (var x in par)
            {
                if (!File.Exists(x.Key)) continue;
                if (!File.Exists(x.Value)) p.devolver.Add(x);
                else if (Sha(x.Key) == Sha(x.Value)) p.backups.Add(x.Key);
                else p.estranhos.Add(x.Key);
            }
        }

        var usados = new HashSet<string>(p.backups, StringComparer.OrdinalIgnoreCase);
        usados.UnionWith(p.estranhos);
        if (p.dllVolta != null) usados.Add(p.dllVolta);
        foreach (var x in p.devolver) usados.Add(x.Key);
        foreach (string f in Arquivos(refw))
        {
            if (usados.Contains(f)) continue;
            string r = Rel(refw, f), n = Path.GetFileName(f);
            string[] partes = r.Split('\\', '/');
            bool emDados = partes[0].Equals("data", StringComparison.OrdinalIgnoreCase);
            if (emDados && partes.Length > 2 && PastaDados.IsMatch(partes[1])) { if (ArqDados.IsMatch(n)) p.dados.Add(f); else p.estranhos.Add(f); }
            else if (partes.Length == 2 && partes[0].Equals("fonts", StringComparison.OrdinalIgnoreCase) && Array.IndexOf(Fontes, n.ToLowerInvariant()) >= 0) p.fontes.Add(f);
            else if (!emDados && ScriptNosso(f)) p.scripts.Add(f);
            else if (!emDados && ScriptConhecido.IsMatch(n)) p.estranhos.Add(f);
            else p.outros.Add(f);
        }
        foreach (string f in Arquivos(J(jogo, "natives"))) p.outros.Add(f); // mods de arquivos soltos: quem abre eles e o REFramework
        foreach (string n in ArqRefw) if (File.Exists(J(jogo, n))) p.refw.Add(J(jogo, n));

        try { p.ini = File.Exists(J(jogo, "ref_ui.ini")) && Regex.IsMatch(File.ReadAllText(J(jogo, "ref_ui.ini")), JanelaNossa.ToString(), RegexOptions.Multiline | RegexOptions.IgnoreCase); } catch { }
        // sai o REFramework que veio com o mod, se nada mais precisa dele. Com outro REFramework ou outro mod, fica
        p.tiraRefw = p.outros.Count == 0 && p.estranhos.Count == 0 && p.devolver.Count == 0 && p.dll != "outro"
            && !(p.dllVolta != null && EhRefw(p.dllVolta)) && (p.dll == "nosso" || p.refw.Count > 0);
        // campanhas com inimigos, armas ou itens aleatorios
        foreach (string n in new[] { "aleatorio.json", "armas.json", "itens_aleatorios.json" })
            try
            {
                string a = J(dados, "coop", n);
                if (File.Exists(a)) p.campanhas = Math.Max(p.campanhas, Regex.Matches(File.ReadAllText(a), "\"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f-]{22}\"\\s*:\\s*\\{", RegexOptions.IgnoreCase).Count);
            }
            catch { }
        return p;
    }

    static void Grupo(string onde, string oque, int n) { if (n > 0) Diz("  - " + onde + ": " + (n == 1 ? T("1 arquivo", "1 file") : n + T(" arquivos", " files")) + (oque.Length > 0 ? " (" + oque + ")" : "")); }
    static List<string> Topos(Plano p) // "outros mods" em poucas linhas: autorun\EMV Engine, plugins\X.dll...
    {
        var l = new List<string>();
        foreach (string f in p.outros)
        {
            string[] x = Rel(p.jogo, f).Split('\\', '/');
            string s = string.Join("\\", x, 0, Math.Min(x.Length, x[0].Equals("natives", StringComparison.OrdinalIgnoreCase) ? 1 : 3));
            if (!l.Contains(s)) l.Add(s);
        }
        return l;
    }

    static void Mostrar(Plano p)
    {
        Diz("\n" + (p.antigo ? T("Pasta deixada pelo desinstalador antigo: ", "Folder left by the old uninstaller: ") : T("Pasta do jogo: ", "Game folder: ")) + p.jogo);
        if (p.TemAlgo) Diz(T("\nVai ser apagado:", "\nThis will be deleted:"));
        else Diz(T("  Não achei nada do RE4 Coop aqui.", "  Nothing from RE4 Coop was found here."));
        Grupo("reframework\\autorun", T("scripts do co-op", "co-op scripts"), p.scripts.Count);
        Grupo("reframework\\data\\coop", T("opções, conexão e registros do mod", "the mod's settings, connection data and logs"), p.dados.Count);
        Grupo("reframework\\fonts", T("letras da placa com o nome", "name tag fonts"), p.fontes.Count);
        Grupo(T("cópias guardadas pelo RE4 Coop", "copies kept by RE4 Coop"), "", p.backups.Count);
        if (p.tiraRefw)
        {
            if (p.dll == "nosso") Diz("  - REFramework: dinput8.dll" + T(", o mesmo que vem com o RE4 Coop. Não achei outro mod usando ele", ", the one that comes with RE4 Coop. No other mod was found using it"));
            Grupo("REFramework", T("configuração e registros que ele cria", "settings and logs it creates"), p.refw.Count);
        }
        else if (p.ini) Diz("  - ref_ui.ini: " + T("só a posição da janela do RE4 Coop", "only the RE4 Coop window position"));

        if (p.dllVolta != null) Diz(T("\nVolta para o lugar o dinput8.dll que você tinha antes: ", "\nYour previous dinput8.dll goes back in place: ") + Path.GetFileName(p.dllVolta));
        if (p.devolver.Count > 0) Diz(T("\nVolta para o lugar o mod Multiplayer RE4R, que o RE4 Coop tinha guardado (", "\nThe Multiplayer RE4R mod, which RE4 Coop had set aside, goes back in place (") + p.devolver.Count + T(" arquivos).", " files)."));

        if (p.outros.Count > 0)
        {
            var t = Topos(p);
            Diz(T("\nFica, porque é de outros mods:", "\nThis stays, because it belongs to other mods:"));
            for (int i = 0; i < t.Count && i < 12; i++) Diz("  - " + t[i]);
            if (t.Count > 12) Diz(T("  - e mais ", "  - and ") + (t.Count - 12) + T(" itens", " more items"));
        }
        if (p.dll == "estranho" || (!p.tiraRefw && p.dll.Length > 0))
            Diz(p.dll == "estranho" ? T("\nO dinput8.dll fica: não é o REFramework, é de outro programa.", "\ndinput8.dll stays: it isn't REFramework, it belongs to something else.")
                : p.dll == "outro" ? T("\nO REFramework fica: não é a versão que vem com o RE4 Coop, então foi posto por você ou por outro mod.", "\nREFramework stays: it isn't the version that comes with RE4 Coop, so you or another mod put it there.")
                : p.dllVolta == null ? T("\nO REFramework (dinput8.dll) fica: outros mods precisam dele.", "\nREFramework (dinput8.dll) stays: other mods need it.") : "");
        foreach (string f in p.estranhos) Diz(T("  Fica, porque não reconheci como deste mod: ", "  Stays, not recognized as part of this mod: ") + Rel(p.jogo, f));
    }

    static void ListaCompleta(Plano p)
    {
        foreach (var l in new[] { p.scripts, p.dados, p.fontes, p.backups }) foreach (string f in l) Diz("    " + Rel(p.jogo, f));
        if (p.tiraRefw) { if (p.dll == "nosso") Diz("    dinput8.dll"); foreach (string f in p.refw) Diz("    " + Rel(p.jogo, f)); }
    }

    // modo: "mod" so o combinado, "fica" sem tirar o REFramework, "tudo" tira tambem o que e de outros mods de REFramework
    static void Executar(Plano p, string modo)
    {
        string jogo = p.jogo, refw = J(jogo, "reframework"), dll = J(jogo, "dinput8.dll");
        if (modo == "tudo")
        {
            // o dinput8.dll de outro programa (que nao e o REFramework) nao entra no "tudo"
            if (p.dllVolta != null && !EhRefw(p.dllVolta)) VoltarDll(p);
            else if (p.dll != "estranho") Apagar(dll);
            foreach (string f in Arquivos(refw)) Apagar(f);
            foreach (string n in ArqRefw) Apagar(J(jogo, n));
            foreach (string d in Pastas(refw)) ApagarVazia(d);
            foreach (string d in Pastas(J(jogo, "natives"))) ApagarVazia(d); // so se ja estava vazia: o jogo nao traz essa pasta
            if (p.antigo) ApagarVazia(jogo);
            return;
        }
        bool tira = p.tiraRefw && modo != "fica";
        foreach (var l in new[] { p.scripts, p.dados, p.fontes, p.backups }) foreach (string f in l) Apagar(f);
        foreach (var x in p.devolver)
            try { Directory.CreateDirectory(Path.GetDirectoryName(x.Value)); File.Move(x.Key, x.Value); }
            catch (Exception e) { falhas.Add(x.Key + "  (" + e.Message.Trim() + ")"); }

        if (p.dllVolta != null) VoltarDll(p);
        else if (tira && p.dll == "nosso") Apagar(dll);

        if (tira) foreach (string f in p.refw) Apagar(f);
        else
        {
            if (p.ini) LimparIni(J(jogo, "ref_ui.ini"));
            // o registro do REFramework cita os scripts do mod; ele comeca um novo cada vez que o jogo abre
            foreach (string n in new[] { ArqRefw[0], ArqRefw[1] }) if (File.Exists(J(jogo, n)) && Contem(J(jogo, n), Encoding.ASCII.GetBytes("coop_"))) Apagar(J(jogo, n));
        }
        foreach (string d in Pastas(refw))
        {
            string n = Path.GetFileName(d);
            // com o REFramework ficando, so saem as pastas vazias que o mod criou
            if (tira || p.antigo || p.dll.Length == 0 || PastaDados.IsMatch(n) || Regex.IsMatch(n, "^(backup_refw|backup_multiplayer_re4r|backup_travadas|autorun_guardados|autorun_pausado|depois_v58|coop_desativados|fonts)$", RegexOptions.IgnoreCase)) ApagarVazia(d);
        }
        if (p.antigo) ApagarVazia(jogo);
    }

    static void VoltarDll(Plano p)
    {
        // troca com volta: se nao der para por o antigo, o atual continua no lugar
        string dll = J(p.jogo, "dinput8.dll"), tmp = dll + ".re4coop_tmp";
        try
        {
            if (File.Exists(tmp)) File.Delete(tmp);
            if (File.Exists(dll)) File.Move(dll, tmp);
            try { File.Move(p.dllVolta, dll); }
            catch { if (File.Exists(tmp)) File.Move(tmp, dll); throw; }
            Apagar(tmp);
        }
        catch (Exception e) { falhas.Add(p.dllVolta + "  (" + e.Message.Trim() + ")"); }
    }

    static void LimparIni(string p)
    {
        try
        {
            var o = new List<string>();
            bool fora = false;
            foreach (string l in File.ReadAllLines(p))
            {
                if (l.StartsWith("[")) fora = JanelaNossa.IsMatch(l);
                if (!fora) o.Add(l);
            }
            File.WriteAllLines(p, o.ToArray());
        }
        catch (Exception e) { falhas.Add(p + "  (" + e.Message.Trim() + ")"); }
    }

    // ---------- achar o jogo ----------
    static List<string> BibliotecasSteam()
    {
        var libs = new List<string>();
        string reg = "";
        try { reg = ((Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) as string) ?? "").Replace('/', '\\'); } catch { }
        foreach (string steam in new[] { reg, @"C:\Program Files (x86)\Steam", @"C:\Program Files\Steam" })
        {
            if (steam.Length == 0) continue;
            string vdf = J(steam, "steamapps", "libraryfolders.vdf");
            if (!File.Exists(vdf)) continue;
            Junta(libs, steam);
            try { foreach (Match m in Regex.Matches(File.ReadAllText(vdf), "\"path\"\\s+\"([^\"]+)\"")) Junta(libs, m.Groups[1].Value.Replace(@"\\", @"\")); } catch { }
        }
        foreach (string d in DiscosFixos()) Junta(libs, J(d, "SteamLibrary"));
        return libs;
    }
    static List<string> DiscosFixos()
    {
        var l = new List<string>();
        foreach (DriveInfo d in DriveInfo.GetDrives()) try { if (d.DriveType == DriveType.Fixed && d.IsReady) l.Add(d.Name); } catch { }
        return l;
    }
    static string PastaApp() { return J(LocalApp, "RE4Coop"); }
    // todas as copias, a que a Steam usa primeiro. Tambem vale pasta sem re4.exe: ao desinstalar o jogo, a Steam deixa os arquivos dos mods
    static List<string> AcharJogos()
    {
        var l = new List<string>();
        var libs = Bibliotecas();
        for (int volta = 0; volta < 2; volta++)
            foreach (string lib in libs)
            {
                string p = J(lib, "steamapps", "common", PastaJogo);
                if (volta == 0 && !File.Exists(J(lib, "steamapps", "appmanifest_2050650.acf"))) continue;
                if (File.Exists(J(p, "re4.exe")) || Directory.Exists(J(p, "reframework"))) Junta(l, p);
            }
        try
        {
            string a = J(PastaApp(), "pasta_do_jogo.txt");
            string g = File.Exists(a) ? File.ReadAllText(a).Trim() : "";
            if (g.Length > 0 && (File.Exists(J(g, "re4.exe")) || Directory.Exists(J(g, "reframework")))) Junta(l, g);
        }
        catch { }
        return l;
    }
    static List<string> PastasAntigas()
    {
        var l = new List<string>();
        foreach (string r in Raizes())
            try { foreach (string d in Directory.GetDirectories(r, "RE4_mods_removidos_*")) if (Regex.IsMatch(Path.GetFileName(d), @"^RE4_mods_removidos_\d{8}_\d{4}$") && !Atalho(d)) l.Add(d); } catch { }
        return l;
    }

    // ---------- jogo ou programa aberto ----------
    // "" = nada aberto; "jogo", "programa" ou "porta" (a versao sem exe roda dentro do PowerShell: so a porta entrega)
    static string ProgramaAberto()
    {
        int eu = Process.GetCurrentProcess().Id;
        foreach (var p in Process.GetProcesses())
        {
            string n = "";
            try { if (p.Id == eu) continue; n = p.ProcessName; } catch { continue; }
            if (n.Equals("re4", StringComparison.OrdinalIgnoreCase)) return "jogo";
            if (n.StartsWith("RE4Coop", StringComparison.OrdinalIgnoreCase) && !n.StartsWith("RE4Coop-Uninstall", StringComparison.OrdinalIgnoreCase)) return "programa";
        }
        try { foreach (var e in System.Net.NetworkInformation.IPGlobalProperties.GetIPGlobalProperties().GetActiveUdpListeners()) if (e.Port == 27400) return "porta"; } catch { }
        return "";
    }
    static bool EsperarFechar()
    {
        while (true)
        {
            string a = Aberto();
            if (a.Length == 0) return true;
            Diz(a == "jogo" ? T("\nO Resident Evil 4 está aberto. Feche o jogo para continuar.", "\nResident Evil 4 is running. Close the game to continue.")
                : a == "programa" ? T("\nO RE4 Coop está aberto. Feche a janela dele para continuar.", "\nRE4 Coop is open. Close its window to continue.")
                : T("\nA porta 27400, que o RE4 Coop usa, está ocupada. Feche a janela do RE4 Coop (na versão sem exe, é uma janela do PowerShell).",
                    "\nPort 27400, which RE4 Coop uses, is in use. Close the RE4 Coop window (in the version without an exe, it's a PowerShell window)."));
            string r = Pergunta(a == "porta" ? T("Aperte Enter depois de fechar, digite S se é outro programa, ou N para cancelar: ", "Press Enter once it's closed, type Y if it's another program, or N to cancel: ")
                : T("Aperte Enter depois de fechar, ou digite N para cancelar: ", "Press Enter once it's closed, or type N to cancel: "));
            if (r.ToUpperInvariant().StartsWith("N") || acabou) return false;
            if (a == "porta" && Sim(r)) return true;
        }
    }
    static bool acabou { get { try { return Console.IsInputRedirected && Console.In.Peek() < 0; } catch { return false; } } }

    // ---------- Registro do Windows e firewall ----------
    const string FW = @"SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules";
    static readonly string[] ChavesValor = {
        @"Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache",
        @"Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Compatibility Assistant\Store",
        @"Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers",
        @"Software\Microsoft\Windows\CurrentVersion\Explorer\FeatureUsage\AppSwitched",
        @"Software\Microsoft\Windows\CurrentVersion\Explorer\FeatureUsage\AppLaunch",
        @"Software\Microsoft\Windows\CurrentVersion\Explorer\FeatureUsage\ShowJumpView",
        @"Software\Microsoft\Windows\CurrentVersion\Explorer\FeatureUsage\AppBadgeUpdated" };
    public static string RaizReg = ""; // os testes usam uma chave de mentira

    public static List<string[]> Rastros() // { chave, valor }
    {
        var l = new List<string[]>();
        if (!Windows) return l;
        foreach (string c in ChavesValor)
            try { using (var k = Registry.CurrentUser.OpenSubKey(RaizReg + c)) if (k != null) foreach (string v in k.GetValueNames()) if (ValorNosso.IsMatch(v)) l.Add(new[] { RaizReg + c, v }); } catch { }
        return l;
    }
    static void ApagarRastros(List<string[]> l)
    {
        foreach (string[] x in l)
            try { using (var k = Registry.CurrentUser.OpenSubKey(x[0], true)) if (k != null) k.DeleteValue(x[1], false); }
            catch (Exception e) { falhas.Add("HKCU\\" + x[0] + " : " + x[1] + "  (" + e.Message.Trim() + ")"); }
    }
    // programas RE4Coop*.exe com regra no firewall (o Windows cria a regra quando a pessoa clica em Permitir)
    public static List<string> ProgramasNoFirewall(IEnumerable<string> regras)
    {
        var l = new List<string>();
        foreach (string r in regras)
        {
            Match m = Regex.Match(r ?? "", @"\|App=([^|]+)\|");
            if (!m.Success) continue;
            string app = Environment.ExpandEnvironmentVariables(m.Groups[1].Value);
            if (ExeNosso.IsMatch(app) && app.IndexOf('"') < 0 && !l.Exists(delegate(string x) { return x.Equals(app, StringComparison.OrdinalIgnoreCase); })) l.Add(app);
        }
        return l;
    }
    public static List<string> Firewall()
    {
        var v = new List<string>();
        if (!Windows || RaizReg.Length > 0) return v;
        try { using (var k = Registry.LocalMachine.OpenSubKey(FW)) if (k != null) foreach (string n in k.GetValueNames()) v.Add(k.GetValue(n) as string); } catch { }
        return ProgramasNoFirewall(v);
    }
    public static string ComandoFirewall(string app) { return "advfirewall firewall delete rule name=all program=\"" + app + "\""; }
    static int TirarDoFirewall() // roda como administrador, numa segunda copia deste programa
    {
        foreach (string app in Firewall())
            try
            {
                var i = new ProcessStartInfo(J(Environment.SystemDirectory, "netsh.exe"), ComandoFirewall(app)) { UseShellExecute = false, CreateNoWindow = true };
                using (var p = Process.Start(i)) p.WaitForExit(20000);
            }
            catch { }
        return Firewall().Count;
    }

    // ---------- arquivos do programa baixados ----------
    static bool ExeDoMod(string p) { return ExeNosso.IsMatch(p) && (Contem(p, Encoding.ASCII.GetBytes("posicao.lua")) || Contem(p, Encoding.Unicode.GetBytes("RE4_mods_removidos_"))); }
    static bool DesinstaladorAntigo(string p) { return p.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) && new FileInfo(p).Length < 200000 && Contem(p, Encoding.Unicode.GetBytes("RE4_mods_removidos_")); }
    static bool PastaSemExe(string d) { return File.Exists(J(d, "RE4 Coop.cmd")) && File.Exists(J(d, "app", "RE4Coop.ps1")) && File.Exists(J(d, "app", "RE4Coop.cs")); }
    static List<string> Programas(List<string> vistos)
    {
        var l = new List<string>();
        var dirs = new List<string>();
        string minha = Path.GetDirectoryName(Eu);
        foreach (string d in new[] { minha, Downloads, AreaTrabalho })
        {
            if (string.IsNullOrEmpty(d) || !Directory.Exists(d)) continue;
            Junta(dirs, d);
            try { foreach (string s in Directory.GetDirectories(d)) if (PastaNossa.IsMatch(Path.GetFileName(s)) && !Atalho(s)) { Junta(dirs, s); foreach (string t in Directory.GetDirectories(s)) if (PastaNossa.IsMatch(Path.GetFileName(t)) && !Atalho(t)) Junta(dirs, t); } } catch { }
        }
        try { string pai = Path.GetDirectoryName(minha); if (pai != null && PastaSemExe(pai)) Junta(dirs, pai); } catch { }
        foreach (string v in vistos) if (File.Exists(v) && !Igual(v, Eu) && ExeDoMod(v)) Junta(l, v);
        foreach (string d in dirs)
            try
            {
                bool tem = false;
                foreach (string f in Directory.GetFiles(d))
                {
                    if (Igual(f, Eu)) continue;
                    string n = Path.GetFileName(f);
                    if (ExeDoMod(f) || DesinstaladorAntigo(f)) { Junta(l, f); tem = true; }
                    else if (Regex.IsMatch(n, @"^RE4 ?Coop.*\.(zip|rar|7z)$", RegexOptions.IgnoreCase)) Junta(l, f);
                }
                if (PastaSemExe(d))
                {
                    foreach (string n in new[] { "RE4 Coop.cmd", "COMO INSTALAR (portugues).txt", "HOW TO INSTALL (English).txt", "REFramework-LICENSE.txt" }) if (File.Exists(J(d, n))) Junta(l, J(d, n));
                    foreach (string n in new[] { "RE4Coop.ps1", "RE4Coop.cs", "Receptor.cs", "Diagnostico.cs", "Rede.cs" }) if (File.Exists(J(d, "app", n))) Junta(l, J(d, "app", n));
                    foreach (string f in Arquivos(J(d, "scripts"))) if (ScriptNosso(f)) Junta(l, f);
                }
                else if (tem && File.Exists(J(d, "REFramework-LICENSE.txt"))) Junta(l, J(d, "REFramework-LICENSE.txt"));
            }
            catch { }
        return l;
    }
    static void PastasDoPrograma(List<string> arqs) // some com a pasta do programa se ela ficou vazia
    {
        var ds = new List<string>();
        foreach (string f in arqs) Junta(ds, Path.GetDirectoryName(f));
        foreach (string d in ds)
        {
            if (Igual(d, Downloads) || Igual(d, AreaTrabalho)) continue;
            string n = Path.GetFileName(d), pai = Path.GetDirectoryName(d);
            if (PastaNossa.IsMatch(n) || n == "app" || n == "scripts") ApagarVazia(d);
            if (pai != null && PastaNossa.IsMatch(Path.GetFileName(pai)) && !Igual(pai, Downloads) && !Igual(pai, AreaTrabalho)) ApagarVazia(pai);
        }
    }
    // um programa aberto nao se apaga: um comando do Windows apaga este arquivo uns segundos depois de ele fechar
    static void ApagarEuMesmo()
    {
        try
        {
            string dir = Path.GetDirectoryName(Eu);
            bool pasta = PastaNossa.IsMatch(Path.GetFileName(dir) ?? "") && !Igual(dir, Downloads) && !Igual(dir, AreaTrabalho);
            var i = new ProcessStartInfo(J(Environment.SystemDirectory, "cmd.exe"),
                "/d /v:off /c \"ping -n 3 127.0.0.1 >nul & del /f /q \"%RE4COOP_EU%\"" + (pasta ? " & rd \"%RE4COOP_PASTA%\"" : "") + "\"")
            { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = Environment.SystemDirectory };
            i.EnvironmentVariables["RE4COOP_EU"] = Eu;
            i.EnvironmentVariables["RE4COOP_PASTA"] = dir; // rd sem /s: so apaga se estiver vazia
            Process.Start(i);
        }
        catch { }
    }

    static bool GuardarCampanhas(Plano p)
    {
        try
        {
            string de = J(p.jogo, "reframework", "data", "coop"), para = J(AreaTrabalho, "RE4 Coop - campanhas aleatorias");
            for (int i = 2; Directory.Exists(para); i++) para = J(AreaTrabalho, "RE4 Coop - campanhas aleatorias (" + i + ")");
            Directory.CreateDirectory(para);
            foreach (string n in new[] { "aleatorio.json", "armas.json", "itens_aleatorios.json" }) if (File.Exists(J(de, n))) File.Copy(J(de, n), J(para, n));
            Diz(T("Guardado em: ", "Saved to: ") + para);
            Diz(T("Se reinstalar o mod, copie esses arquivos para reframework\\data\\coop antes de abrir o jogo.", "If you reinstall the mod, copy these files to reframework\\data\\coop before starting the game."));
            return true;
        }
        catch (Exception e) { Diz(T("Não consegui guardar: ", "Could not save: ") + e.Message); return false; }
    }

    static int Main(string[] args)
    {
        if (args.Length == 1 && args[0] == "--firewall") return TirarDoFirewall();
        try { Console.Title = "RE4 Coop - Uninstall"; } catch { }
        try { return Rodar(args); }
        catch (Exception e) { return Fim(T("Erro: ", "Error: ") + e.Message, 1); }
    }

    public static int Rodar(string[] args)
    {
        falhas.Clear(); apagados = 0;
        var jogos = args.Length > 0 ? new List<string> { args[0].Trim('"') } : AcharJogos();
        LerIdioma(jogos);
        Diz(T("=== Desinstalar o RE4 Coop ===", "=== Uninstall RE4 Coop ==="));
        Diz(T("Nada é apagado antes de você confirmar. Seus saves e os arquivos do jogo não são tocados.", "Nothing is deleted before you confirm. Your saves and the game files are not touched."));
        if (!EsperarFechar()) return Fim(T("Cancelado. Nada foi mudado.", "Cancelled. Nothing was changed."), 2);

        if (jogos.Count == 0)
        {
            string r = Pergunta(T("\nNão achei o Resident Evil 4. Cole o caminho da pasta do jogo (onde fica o re4.exe), ou só aperte Enter se ele já foi desinstalado:\n",
                "\nResident Evil 4 not found. Paste the game folder path (where re4.exe is), or just press Enter if the game was already uninstalled:\n"));
            if (r.Length > 0) jogos.Add(r);
        }
        var planos = new List<Plano>();
        foreach (string j in jogos)
        {
            if (!File.Exists(J(j, "re4.exe")) && !Directory.Exists(J(j, "reframework"))) { Diz(T("\nNessa pasta não tem o re4.exe: ", "\nre4.exe is not in that folder: ") + j); continue; }
            var p = Varrer(j);
            if (p.TemAlgo) planos.Add(p); else if (jogos.Count > 1 || p.outros.Count > 0 || p.dll.Length > 0) Mostrar(p);
        }
        if (planos.Count == 0 && jogos.Count > 0 && args.Length == 0)
        {
            string r = Pergunta(T("\nNão achei o mod nessa pasta. Se o seu jogo fica em outra, cole o caminho dela aqui, ou só aperte Enter para seguir:\n",
                "\nThe mod wasn't found in that folder. If your game is somewhere else, paste its path here, or just press Enter to go on:\n"));
            if (r.Length > 0 && (File.Exists(J(r, "re4.exe")) || Directory.Exists(J(r, "reframework")))) { var p = Varrer(r); if (p.TemAlgo) planos.Add(p); else Mostrar(p); }
            else if (r.Length > 0) Diz(T("Nessa pasta não tem o re4.exe.", "re4.exe is not in that folder."));
        }
        if (args.Length == 0) foreach (string a in PastasAntigas()) { var p = Varrer(a); p.antigo = true; if (p.TemAlgo || Arquivos(a).Count == 0) planos.Add(p); }

        // fora da pasta do jogo
        var app = Arquivos(PastaApp()).FindAll(delegate(string f) { return Regex.IsMatch(Path.GetFileName(f), @"^(pasta_do_jogo|jogador)\.txt$", RegexOptions.IgnoreCase); });
        bool temApp = Directory.Exists(PastaApp());
        var fw = Firewall();
        var rastros = Rastros();
        var vistos = new List<string>(fw);
        foreach (string[] x in rastros) vistos.Add(Regex.Replace(x[1], @"\.(FriendlyAppName|ApplicationCompany)$", ""));
        bool temPC = temApp || fw.Count > 0 || rastros.Count > 0;

        if (args.Length > 0) temPC = false; // pasta indicada a mao: so ela

        if (planos.Count == 0 && !temPC)
        {
            Diz(T("\nNão achei nada do RE4 Coop instalado neste PC.", "\nNo RE4 Coop installation was found on this PC."));
            return args.Length == 0 ? Programa(vistos, 0) : Fim("", 0);
        }
        if (planos.Count > 1) Diz(T("\nAchei o mod em ", "\nThe mod was found in ") + planos.Count + T(" pastas. Vou perguntar uma por uma.", " folders. I'll ask about each one."));

        bool todos = true, algum = false;
        for (int i = 0; i < Math.Max(planos.Count, 1); i++)
        {
            Plano p = i < planos.Count ? planos[i] : null;
            bool ultimo = i >= planos.Count - 1, pc = ultimo && todos && temPC;
            if (p != null) Mostrar(p);
            if (pc)
            {
                Diz(T("\nFora da pasta do jogo, também sai:", "\nOutside the game folder, this also goes:"));
                if (temApp) Diz("  - " + PastaApp() + T(" (pasta do jogo e número de jogador guardados pelo mod)", " (game folder and player number saved by the mod)"));
                if (rastros.Count > 0) Diz(T("  - Registro do Windows: ", "  - Windows registry: ") + rastros.Count + T(" anotações que o Windows fez ao abrir os RE4Coop*.exe", " entries Windows made when the RE4Coop*.exe files were opened"));
                if (fw.Count > 0) Diz(T("  - Firewall do Windows: a permissão de ", "  - Windows Firewall: the permission of ") + fw.Count + T(" RE4Coop*.exe (o Windows vai pedir sua autorização)", " RE4Coop*.exe (Windows will ask you to allow this)"));
            }
            if (p != null && p.campanhas > 0)
            {
                Diz(T("\nATENÇÃO: campanhas começadas com inimigos, armas ou itens aleatórios: " + p.campanhas + ".",
                    "\nWARNING: campaigns started with random enemies, weapons or items: " + p.campanhas + "."));
                Diz(T("O save continua no lugar, mas sem o mod o jogo pode travar ao abrir uma campanha com inimigos aleatórios. Com armas ou itens aleatórios, abrir sem o mod ainda não foi testado. Nas campanhas normais não há problema conhecido.",
                    "The save stays in place, but without the mod the game may freeze when you open a campaign with random enemies. Opening one with random weapons or items without the mod hasn't been tested. Normal campaigns have no known problem."));
            }
            bool temTudo = p != null && (p.outros.Count > 0 || p.devolver.Count > 0 || p.dll == "outro" || p.dllVolta != null || p.estranhos.Count > 0);
            string modo = null;
            while (modo == null)
            {
                Diz("");
                Diz(T("  S = desinstalar", "  Y = uninstall"));
                if (p != null && p.tiraRefw && p.dll == "nosso") Diz(T("  F = desinstalar, mas deixar o REFramework (se você usa outros mods, como os do Fluffy Mod Manager)", "  F = uninstall, but keep REFramework (if you use other mods, such as Fluffy Mod Manager ones)"));
                if (temTudo) Diz(T("  TUDO = apagar também o REFramework e os outros mods dele listados acima", "  ALL = also delete REFramework and its other mods listed above")
                    + (Arquivos(J(p.jogo, "natives")).Count > 0 ? T(" (a pasta natives fica)", " (the natives folder stays)") : ""));
                if (p != null) Diz(T("  L = ver a lista completa de arquivos", "  L = see the full list of files"));
                string r = Pergunta(T("Digite a opção e aperte Enter (só Enter cancela): ", "Type an option and press Enter (Enter alone cancels): "));
                if (Sim(r)) modo = "mod";
                else if (p != null && p.tiraRefw && r.ToUpperInvariant() == "F") modo = "fica";
                else if (temTudo && Tudo(r)) modo = "tudo";
                else if (p != null && r.ToUpperInvariant() == "L") ListaCompleta(p);
                else if (r.Length == 0 || r.ToUpperInvariant().StartsWith("N")) modo = "";
            }
            if (modo == "") { todos = false; Diz(T("Cancelado. Nada foi mudado nesta pasta.", "Cancelled. Nothing was changed in this folder.")); continue; }
            // o jogo pode ter sido aberto enquanto a pergunta esperava
            if (!EsperarFechar()) { todos = false; continue; }
            if (p != null)
            {
                if (p.campanhas > 0 && Sim(Pergunta(T("Guardar na Área de Trabalho uma cópia do sorteio dessas campanhas, para poder reinstalar e continuar? (S/N): ", "Save a copy of these campaigns' random data on the Desktop, so you can reinstall and continue? (Y/N): "))) && !GuardarCampanhas(p)
                    && !Sim(Pergunta(T("Continuar mesmo assim? (S/N): ", "Continue anyway? (Y/N): ")))) { todos = false; continue; }
                Executar(p, modo);
                var d = Varrer(p.jogo);
                int sobrou = Directory.Exists(p.jogo) ? d.scripts.Count + d.dados.Count + d.fontes.Count + d.backups.Count : 0;
                Diz(sobrou == 0 ? T("\nPronto nesta pasta: nenhum arquivo do RE4 Coop ficou.", "\nDone in this folder: no RE4 Coop file is left.") : T("\nNesta pasta sobraram ", "\nIn this folder, ") + sobrou + T(" arquivos do RE4 Coop.", " RE4 Coop files are left."));
                if (modo != "tudo") foreach (string f in d.estranhos) Diz(T("  Ficou: ", "  Left: ") + f);
                algum = true;
            }
            if (pc)
            {
                foreach (string f in app) Apagar(f);
                foreach (string x in Pastas(PastaApp())) ApagarVazia(x);
                if (Directory.Exists(PastaApp())) falhas.Add(PastaApp() + T("  (tem arquivos que não são do mod)", "  (it has files that aren't from the mod)"));
                ApagarRastros(rastros);
                if (fw.Count > 0) PedirFirewall();
                algum = true;
            }
        }
        if (falhas.Count > 0)
        {
            Diz(T("\nNão consegui tirar:", "\nCould not remove:"));
            foreach (string f in falhas) Diz("  - " + f);
            Diz(T("Feche o jogo, a Steam e o que estiver usando esses arquivos, e abra este desinstalador de novo.", "Close the game, Steam and anything using these files, then open this uninstaller again."));
            falhas.Clear();
            return Fim("", 1);
        }
        if (!algum) return Fim(T("Cancelado. Nada foi mudado.", "Cancelled. Nothing was changed."), 2);
        Diz("\n" + (todos ? T("O RE4 Coop foi desinstalado.", "RE4 Coop was uninstalled.") : T("Terminei nas pastas que você confirmou.", "Finished in the folders you confirmed.")) + T(" Arquivos apagados: ", " Files deleted: ") + apagados);
        return todos && args.Length == 0 ? Programa(vistos, 0) : Fim("", 0);
    }

    static void PedirFirewall()
    {
        Diz(T("O Windows vai pedir autorização para tirar a permissão do firewall.", "Windows will ask you to allow removing the firewall permission."));
        try
        {
            var i = new ProcessStartInfo(Eu, "--firewall") { UseShellExecute = true, Verb = "runas", WindowStyle = ProcessWindowStyle.Hidden };
            using (var p = Process.Start(i)) p.WaitForExit(60000);
        }
        catch { }
        foreach (string f in Firewall())
            falhas.Add(T("Firewall: ", "Firewall: ") + f + T("  (para tirar à mão: Segurança do Windows > Firewall > Permitir um aplicativo pelo firewall)", "  (to remove it by hand: Windows Security > Firewall > Allow an app through firewall)"));
    }

    static int Programa(List<string> vistos, int cod)
    {
        var l = Programas(vistos);
        Diz(l.Count > 0 ? T("\nFaltam os arquivos do programa que você baixou:", "\nThe program files you downloaded are still here:") : T("\nFalta só este desinstalador:", "\nOnly this uninstaller is left:"));
        foreach (string f in l) Diz("  - " + f);
        Diz("  - " + Eu + (l.Count > 0 ? T(" (este desinstalador)", " (this uninstaller)") : ""));
        if (!Sim(Pergunta(T("Apagar também? Digite S e aperte Enter (só Enter deixa como está): ", "Delete them too? Type Y and press Enter (Enter alone leaves them): "))))
            return Fim(T("Certo, esses arquivos ficaram. Pode apagar à mão quando quiser.", "OK, these files stay. You can delete them by hand any time."), cod);
        foreach (string f in l) Apagar(f);
        PastasDoPrograma(l);
        foreach (string f in falhas) Diz(T("Não consegui apagar: ", "Could not delete: ") + f);
        Diz(T("\nPronto. Este desinstalador se apaga sozinho quando a janela fechar.", "\nDone. This uninstaller deletes itself when this window closes."));
        int c = Fim("", falhas.Count > 0 ? 1 : cod);
        ApagarEuMesmo();
        return c;
    }
}