using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;

// v115: instalacao limpa. Antes de por os scripts, tira da frente tudo o que e DESTE mod e nao e desta versao: scripts antigos, a versao em .dll
// (Nexus / Fluffy), os textos dela na pasta do jogo e os arquivos de troca de uma sessao antiga. Nada e apagado de vez: vai para
// reframework\coop_guardados. Fica como esta: saves, opcoes do F10, seeds, portas, o que o mod aprendeu e tudo de outros mods.
static class Limpeza
{
    static readonly Regex Nome = new Regex(@"^!?coop_[^\\/]*\.lua(\.bak)?$|^posicao\.lua\.bak$", RegexOptions.IgnoreCase);
    static readonly Regex Marca = new Regex(@"RE4 ?Coop|coop/[a-z0-9_]+\.json|coop_(versao|tr|papel|estado|menu|cfg|parceiro|host|dev|extras|ao_carregar)\b", RegexOptions.IgnoreCase);
    static readonly Regex Dll = new Regex(@"^re4_coop(_\d+p)?\.dll$", RegexOptions.IgnoreCase);
    static readonly string[] Textos = { "RE4Coop-README.txt", "RE4Coop-LEIA-ME.txt", "RE4Coop-LICENSES.txt" };
    static readonly Regex Troca = new Regex(@"^(remote(_\d+|_n)?|local|status|ping|copiar|steam|steam_pedido|steam_fotos)\.json(\.tmp)?$", RegexOptions.IgnoreCase);

    public class Resultado { public int Scripts, Presos; public bool TinhaDll, DllPresa; public readonly List<string> Nomes = new List<string>(); }

    static bool Guardar(string jogo, string p)
    {
        try
        {
            string bk = Path.Combine(jogo, "reframework", "coop_guardados");
            Directory.CreateDirectory(bk);
            string d = Path.Combine(bk, Path.GetFileName(p));
            var a = File.GetAttributes(p);
            if ((a & FileAttributes.ReadOnly) != 0) File.SetAttributes(p, a & ~FileAttributes.ReadOnly);
            if (File.Exists(d)) { File.SetAttributes(d, FileAttributes.Normal); File.Delete(d); }
            File.Move(p, d);
            return true;
        }
        catch { return false; }
    }
    static string[] Lista(string dir) { try { return Directory.Exists(dir) ? Directory.GetFiles(dir) : new string[0]; } catch { return new string[0]; } }

    // destaVersao: nomes dos arquivos que esta versao poe em autorun
    public static Resultado Rodar(string jogo, ICollection<string> destaVersao, bool jogoAberto)
    {
        var r = new Resultado();
        var meus = new HashSet<string>(destaVersao, StringComparer.OrdinalIgnoreCase);
        foreach (string p in Lista(Path.Combine(jogo, "reframework", "plugins")))
        {
            if (!Dll.IsMatch(Path.GetFileName(p))) continue;
            r.TinhaDll = true;
            if (Guardar(jogo, p)) r.Nomes.Add(Path.GetFileName(p)); else r.DllPresa = true;
        }
        foreach (string p in Lista(Path.Combine(jogo, "reframework", "autorun")))
        {
            string n = Path.GetFileName(p);
            if (!Nome.IsMatch(n) || meus.Contains(n)) continue;
            string t;
            try { t = File.ReadAllText(p, Encoding.GetEncoding(28591)); } catch { r.Presos++; continue; }
            if (t.Trim('\0', ' ', '\r', '\n').Length > 0 && !Marca.IsMatch(t)) continue; // nome parecido, mas de outro mod
            if (Guardar(jogo, p)) { r.Scripts++; r.Nomes.Add(n); } else r.Presos++;
        }
        foreach (string n in Textos) { string p = Path.Combine(jogo, n); if (File.Exists(p)) Guardar(jogo, p); }
        // o modinfo.ini so existe na pasta do jogo se alguem extraiu o zip da .dll a mao; o de outro mod fica
        try
        {
            string mi = Path.Combine(jogo, "modinfo.ini");
            if (File.Exists(mi) && Regex.IsMatch(File.ReadAllText(mi), @"RE4 ?Coop|re4_coop", RegexOptions.IgnoreCase)) Guardar(jogo, mi);
        }
        catch { }
        // recados de uma sessao antiga (este programa escreve os novos logo em seguida). Com o jogo aberto, ele pode estar usando agora
        if (!jogoAberto)
            foreach (string p in Lista(Path.Combine(jogo, "reframework", "data", "coop")))
                if (Troca.IsMatch(Path.GetFileName(p))) try { File.Delete(p); } catch { }
        return r;
    }
}
