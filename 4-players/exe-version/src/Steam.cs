using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

// Conexao pela Steam, com convite. Duas metades:
//   SteamRede   roda num segundo processo deste mesmo exe ("--steam"), aberto so enquanto o RE4 esta aberto. Usa a steam_api64.dll que ja
//               vem na pasta do jogo e a Steam aberta na conta do jogador; nunca ve senha. Leva os pacotes entre a rede da Steam
//               (ISteamNetworkingSockets) e a porta UDP do co-op, por 127.0.0.1.
//   SteamPonte  roda no programa principal: abre e fecha o outro processo e conversa com o menu do jogo.
// Versao de 4 jogadores: a sala tem 4 lugares e cada convidado se liga so com quem hospeda (estrela). No PC de quem hospeda cada convidado
// ganha uma porta local, entao para a Rede ele e so mais um endereco (127.0.0.1:porta), e o host repassa os dados entre os convidados como
// ja fazia por IP. Pacotes, ritmo e aperto de mao ficam iguais. Quem entra pela Steam e quem entra por IP podem jogar juntos.
// Por que outro processo: a Steam considera o jogo aberto enquanto existir um processo usando o numero dele. Com o RE4 fechado, este
// processo tambem fecha, senao a Steam nao deixaria abrir o jogo de novo.

static class SteamRede
{
    const string D = "steam_api64";
    const CallingConvention C = CallingConvention.Cdecl;
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr LoadLibrary(string arq);
    [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);

    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_Init();
    [DllImport(D, CallingConvention = C)] static extern void SteamAPI_Shutdown();
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_GetHSteamPipe();
    [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ManualDispatch_Init();
    [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ManualDispatch_RunFrame(int pipe);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ManualDispatch_GetNextCallback(int pipe, out Aviso a);
    [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ManualDispatch_FreeLastCallback(int pipe);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ManualDispatch_GetAPICallResult(int pipe, ulong h, IntPtr p, int tam, int qual, [MarshalAs(UnmanagedType.I1)] out bool falhou);
    [StructLayout(LayoutKind.Sequential, Pack = 8)] struct Aviso { public int usuario, qual; public IntPtr dados; public int tam; }

    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_SteamUser_v021();
    [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamUser_GetSteamID(IntPtr s);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamUser_BLoggedOn(IntPtr s);

    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_SteamFriends_v017();
    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_ISteamFriends_GetPersonaName(IntPtr s);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamFriends_GetFriendCount(IntPtr s, int quais);
    [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamFriends_GetFriendByIndex(IntPtr s, int i, int quais);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamFriends_GetFriendPersonaState(IntPtr s, ulong id);
    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_ISteamFriends_GetFriendPersonaName(IntPtr s, ulong id);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamFriends_GetFriendGamePlayed(IntPtr s, ulong id, out JogoDele j);
    [StructLayout(LayoutKind.Sequential, Pack = 8)] struct JogoDele { public ulong jogo; public uint ip; public ushort porta, porta2; public ulong sala; }

    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_SteamMatchmaking_v009();
    [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_CreateLobby(IntPtr s, int tipo, int max);
    [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_JoinLobby(IntPtr s, ulong sala);
    [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamMatchmaking_LeaveLobby(IntPtr s, ulong sala);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamMatchmaking_InviteUserToLobby(IntPtr s, ulong sala, ulong id);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(IntPtr s, ulong sala);
    [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex(IntPtr s, ulong sala, int i);
    [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_GetLobbyOwner(IntPtr s, ulong sala);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamMatchmaking_SetLobbyData(IntPtr s, ulong sala, [MarshalAs(UnmanagedType.LPStr)] string k, [MarshalAs(UnmanagedType.LPStr)] string v);
    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_ISteamMatchmaking_GetLobbyData(IntPtr s, ulong sala, [MarshalAs(UnmanagedType.LPStr)] string k);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamMatchmaking_RequestLobbyData(IntPtr s, ulong sala);

    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_SteamNetworkingUtils_SteamAPI_v004();
    [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess(IntPtr s);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingUtils_GetRelayNetworkStatus(IntPtr s, IntPtr detalhes);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamNetworkingUtils_SetGlobalConfigValueInt32(IntPtr s, int qual, int v);

    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingUtils_GetPOPCount(IntPtr s);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingUtils_GetPOPList(IntPtr s, [Out] uint[] l, int n);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingUtils_GetDirectPingToPOP(IntPtr s, uint pop);

    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_SteamNetworkingSockets_SteamAPI_v012();
    [DllImport(D, CallingConvention = C)] static extern uint SteamAPI_ISteamNetworkingSockets_CreateListenSocketP2P(IntPtr s, int porta, int n, IntPtr op);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamNetworkingSockets_CloseListenSocket(IntPtr s, uint escuta);
    [DllImport(D, CallingConvention = C)] static extern uint SteamAPI_ISteamNetworkingSockets_ConnectP2P(IntPtr s, byte[] quem, int porta, int n, byte[] op);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingSockets_AcceptConnection(IntPtr s, uint con);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamNetworkingSockets_CloseConnection(IntPtr s, uint con, int motivo, [MarshalAs(UnmanagedType.LPStr)] string texto, [MarshalAs(UnmanagedType.I1)] bool esperar);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingSockets_SendMessageToConnection(IntPtr s, uint con, byte[] p, uint tam, int modo, IntPtr num);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingSockets_ReceiveMessagesOnConnection(IntPtr s, uint con, [Out] IntPtr[] m, int max);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamNetworkingSockets_GetConnectionInfo(IntPtr s, uint con, IntPtr info);
    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingSockets_GetConnectionRealTimeStatus(IntPtr s, uint con, IntPtr rapido, int n, IntPtr faixas);
    [DllImport(D, CallingConvention = C)] static extern void SteamAPI_SteamNetworkingMessage_t_Release(IntPtr m);

    [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamMatchmaking_SetLobbyMemberData(IntPtr s, ulong sala, [MarshalAs(UnmanagedType.LPStr)] string k, [MarshalAs(UnmanagedType.LPStr)] string v);
    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_ISteamMatchmaking_GetLobbyMemberData(IntPtr s, ulong sala, ulong id, [MarshalAs(UnmanagedType.LPStr)] string k);

    [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamFriends_GetMediumFriendAvatar(IntPtr s, ulong id);
    [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_SteamUtils_v010();
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamUtils_GetImageSize(IntPtr s, int foto, out uint w, out uint h);
    [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamUtils_GetImageRGBA(IntPtr s, int foto, [Out] byte[] b, int tam);

    // sem fila: o que nao pode sair ja e descartado (o proximo pacote e mais novo)
    const int MODO = 1 | 4; // NoNagle, NoDelay
    const ulong RE4 = 2050650;
    // porta virtual so do mod: o proprio re4.exe tambem conhece a rede da Steam, na mesma conta, e as conversas dos dois nao podem se misturar
    const int VIA = 2741; // a de 2 jogadores usa a 2740
    const string MARCA = "re4coop", SELO = "4p18"; // so entra na sala quem usa a mesma versao
    const int CONVIDADOS = 3;

    static IntPtr usuario, amigos, salas, rede, util, geral;
    static int pipe;
    static StreamWriter fala;
    static readonly object te = new object();
    static readonly Queue<string> pedidos = new Queue<string>();
    static readonly Stopwatch rel = Stopwatch.StartNew();
    static bool privada;                     // so para teste: sala que nenhum amigo ve
    static volatile bool sair;

    static bool hospedando;                  // quero ter uma sala aberta
    static ulong sala, dono;                 // dono = quem hospeda, quando eu sou o convidado
    // v120: qualquer um da sala pode convidar pela Steam. Quem chega le aqui quem hospeda, e nao confia no "dono" da Steam: se quem
    // hospeda sai, a Steam passa a sala para um convidado, e o novo ficaria ligando para quem nao hospeda. "0" = quem hospedava foi embora
    const string QUEM = "re4host";
    static ulong voltarA;                    // hospedando: a sala de onde a Steam me tirou. Volto para ela, porque os convites ja mandados sao dela
    static ulong entrando; static long entrandoEm, criandoEm = -100000, procureiEm;
    static bool criando, semRede;
    static readonly List<ulong> convidar = new List<ulong>();
    static ulong eu;
    // Quem liga e sempre o convidado; quem hospeda so aceita.
    class Par
    {
        public ulong id; public byte[] quem;
        public UdpClient udp; public int porta; public volatile bool fim; // a porta local dele: por ela a Rede fala com ele
        public volatile uint con;            // a ligacao de agora; 0 = nenhuma
        public long visto, entrou, abriu, abertaEm, proxima;
        public int estado, motivo, tentativas, enviados, recebidos;
        public bool tentou;                  // ja houve alguma ligacao com ele
        public bool rele;                    // true = so pelos servidores da Steam, sem tentar o caminho direto
        public string ligacao = "", passo = "", nome = "";
    }
    static volatile Par[] pares = new Par[0]; // com quem troco pacotes: ate 3 quando hospedo, so quem hospeda quando entro. Lista nova a cada mudanca
    static Par Achar(ulong id) { foreach (Par x in pares) if (x.id == id) return x; return null; }
    static uint escuta; static IPEndPoint coop;
    class Espera { public uint con; public ulong id; public long em; }
    static readonly List<Espera> esperando = new List<Espera>();

    static void Dizer(string s) { lock (te) { try { fala.WriteLine("@" + s); fala.Flush(); } catch { sair = true; } } }
    static byte[] Quem(ulong id)
    {
        // SteamNetworkingIdentity: tipo 16 (conta da Steam), tamanho 8, numero
        byte[] b = new byte[136];
        b[0] = 16; b[4] = 8; Array.Copy(BitConverter.GetBytes(id), 0, b, 8, 8);
        return b;
    }
    static string Texto(IntPtr p)
    {
        if (p == IntPtr.Zero) return "";
        int n = 0; while (n < 512 && Marshal.ReadByte(p, n) != 0) n++;
        byte[] b = new byte[n]; Marshal.Copy(p, b, 0, n);
        return Regex.Replace(Encoding.UTF8.GetString(b), @"[\x00-\x1f\x7f]", " ").Trim();
    }
    // a fonte do menu so tem letras latinas, gregas e russas: letra enfeitada vira a letra comum, e emoji e o resto saem
    static string Limpo(string s)
    {
        try { s = s.Normalize(NormalizationForm.FormKC); } catch { }
        var sb = new StringBuilder();
        foreach (char c in s)
        {
            bool tem = c >= ' ' && c < 0x7f || c >= 0xa1 && c < 0x300 && c != 0xad || c >= 0x370 && c < 0x530 || c >= 0x1e00 && c < 0x2000 || c >= 0x2013 && c < 0x2027 || c == 0x20ac || c == 0x2122
                || c >= 0x3041 && c < 0x3100 || c >= 0x4e00 && c < 0xa000 || c >= 0xac00 && c < 0xd7a4; // v119: chines, japones e coreano
            if (tem && !char.IsControl(c)) sb.Append(c); else if (sb.Length > 0 && sb[sb.Length - 1] != ' ' && char.IsWhiteSpace(c)) sb.Append(' ');
        }
        return Regex.Replace(sb.ToString(), " {2,}", " ").Trim();
    }
    static string Nome(ulong id) { string s = Limpo(Texto(SteamAPI_ISteamFriends_GetFriendPersonaName(amigos, id))); return s.Length > 0 && s != "[unknown]" ? s : "#" + id % 10000; } // amigo de amigo: a Steam manda o nome um pouco depois

    // Fotos: o menu do jogo nao sabe abrir imagem, so desenhar retangulos. A foto da Steam (64 x 64) vira uma grade de 32 x 32 dentro de um
    // circulo, juntando vizinhos de cor parecida, com no maximo 360 retangulos. Cada um: x, y, largura, altura (letras) e a cor.
    const int LADO = 32;
    static readonly Queue<ulong> querFoto = new Queue<ulong>(); static readonly Dictionary<ulong, int> foto = new Dictionary<ulong, int>();
    static void Foto()
    {
        if (querFoto.Count == 0) return;
        ulong id = querFoto.Dequeue();
        int f = SteamAPI_ISteamFriends_GetMediumFriendAvatar(amigos, id), vezes;
        uint w, h;
        if (f <= 0 || !SteamAPI_ISteamUtils_GetImageSize(geral, f, out w, out h) || w < LADO || h < LADO || w > 256 || h > 256)
        {
            foto.TryGetValue(id, out vezes); foto[id] = vezes + 1;
            if (vezes < 20) querFoto.Enqueue(id); // a Steam ainda esta buscando
            return;
        }
        byte[] b = new byte[w * h * 4];
        if (SteamAPI_ISteamUtils_GetImageRGBA(geral, f, b, b.Length)) Dizer("foto " + id + " " + Blocos(b, (int)w, (int)h));
    }
    public static string Blocos(byte[] b, int w, int h)
    {
        int[,] c = new int[LADO * LADO, 3]; bool[] fora = new bool[LADO * LADO];
        for (int y = 0; y < LADO; y++) for (int x = 0; x < LADO; x++)
        {
            int k = y * LADO + x, n = 0;
            double dx = x + 0.5 - LADO / 2.0, dy = y + 0.5 - LADO / 2.0;
            fora[k] = dx * dx + dy * dy > LADO * LADO / 4.0;
            for (int v = y * h / LADO; v < Math.Max(y * h / LADO + 1, (y + 1) * h / LADO); v++) for (int u = x * w / LADO; u < Math.Max(x * w / LADO + 1, (x + 1) * w / LADO); u++)
            { n++; for (int i = 0; i < 3; i++) c[k, i] += b[(v * w + u) * 4 + i]; }
            for (int i = 0; i < 3; i++) c[k, i] /= n;
        }
        for (int folga = 6; ; folga += 5)
        {
            var sb = new StringBuilder(); bool[] ja = (bool[])fora.Clone(); int total = 0;
            for (int k = 0; k < ja.Length; k++)
            {
                if (ja[k]) continue;
                int x = k % LADO, y = k / LADO, lw = 1, lh = 1;
                while (x + lw < LADO && Perto(c, ja, k, k + lw, folga)) lw++;
                while (y + lh < LADO) { bool t = true; for (int i = 0; i < lw && t; i++) t = Perto(c, ja, k, k + lh * LADO + i, folga); if (!t) break; lh++; }
                int r = 0, g = 0, a = 0;
                for (int v = 0; v < lh; v++) for (int u = 0; u < lw; u++) { int q = k + v * LADO + u; ja[q] = true; r += c[q, 0]; g += c[q, 1]; a += c[q, 2]; }
                int m = lw * lh; total++;
                sb.Append((char)('0' + x)).Append((char)('0' + y)).Append((char)('0' + lw)).Append((char)('0' + lh)).Append((r / m << 16 | g / m << 8 | a / m).ToString("x6"));
            }
            if (total <= 360) return sb.ToString();
        }
    }
    static bool Perto(int[,] c, bool[] ja, int k, int q, int folga)
    {
        return !ja[q] && Math.Abs(c[k, 0] - c[q, 0]) <= folga && Math.Abs(c[k, 1] - c[q, 1]) <= folga && Math.Abs(c[k, 2] - c[q, 2]) <= folga;
    }

    // RE4Coop.exe --steam <steam_api64.dll> <pid do jogo> <porta do co-op> [privada]
    public static void Rodar(string[] a)
    {
        fala = new StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false));
        try { Servir(a); }
        catch (DllNotFoundException) { Dizer("erro dll"); }
        catch (EntryPointNotFoundException e) { Dizer("log " + e.Message); Dizer("erro dll"); }
        catch (Exception e) { Dizer("log " + e.GetType().Name + " " + e.Message.Replace('\n', ' ').Replace('\r', ' ')); Dizer("erro outro"); }
        Environment.Exit(0);
    }

    static void Servir(string[] a)
    {
        int porta = int.Parse(a[3]);
        privada = a.Length > 4 && a[4] == "privada";
        Environment.SetEnvironmentVariable("SteamAppId", RE4.ToString());
        Environment.SetEnvironmentVariable("SteamGameId", RE4.ToString());
        try { timeBeginPeriod(1); } catch { }
        try { if (LoadLibrary(a[1]) == IntPtr.Zero) { Dizer("erro dll"); return; } } catch (DllNotFoundException) { } catch (EntryPointNotFoundException) { }
        Vigiar(int.Parse(a[2]));
        if (!SteamAPI_Init()) { Dizer("erro init"); return; }
        try
        {
            SteamAPI_ManualDispatch_Init();
            pipe = SteamAPI_GetHSteamPipe();
            usuario = SteamAPI_SteamUser_v021(); amigos = SteamAPI_SteamFriends_v017(); salas = SteamAPI_SteamMatchmaking_v009();
            util = SteamAPI_SteamNetworkingUtils_SteamAPI_v004(); rede = SteamAPI_SteamNetworkingSockets_SteamAPI_v012(); geral = SteamAPI_SteamUtils_v010();
            if (usuario == IntPtr.Zero || amigos == IntPtr.Zero || salas == IntPtr.Zero || util == IntPtr.Zero || rede == IntPtr.Zero || geral == IntPtr.Zero) { Dizer("erro dll"); return; }
            // o limite de fabrica (256 KB/s) fica perto do que o co-op usa numa cena cheia; isto so levanta o teto, nao manda mais
            SteamAPI_ISteamNetworkingUtils_SetGlobalConfigValueInt32(util, 11, 2 << 20); // SendRateMax
            SteamAPI_ISteamNetworkingUtils_SetGlobalConfigValueInt32(util, 10, 2 << 20); // SendRateMin
            SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess(util);
            eu = SteamAPI_ISteamUser_GetSteamID(usuario);

            coop = new IPEndPoint(IPAddress.Loopback, porta);
            Dizer("pronto " + eu + " 0 " + Texto(SteamAPI_ISteamFriends_GetPersonaName(amigos)));
            Laco();
        }
        finally
        {
            try { Fechar(); } catch { }
            SteamAPI_Shutdown();
        }
    }

    // fecha junto com o jogo ou com o programa principal, o que vier primeiro
    static void Vigiar(int pid)
    {
        var j = new Thread(delegate() { try { while (true) { Process.GetProcessById(pid).Dispose(); Thread.Sleep(500); } } catch { } Dizer("log fechando: o jogo fechou"); Acabar(); }); // da erro quando o jogo ja nao existe
        j.IsBackground = true; j.Start();
        var l = new Thread(delegate()
        {
            try
            {
                using (var r = new StreamReader(Console.OpenStandardInput(), new UTF8Encoding(false)))
                {
                    string s;
                    while ((s = r.ReadLine()) != null && s != "sair") lock (pedidos) pedidos.Enqueue(s);
                }
            }
            catch { }
            Dizer("log fechando: o programa fechou");
            Acabar();
        });
        l.IsBackground = true; l.Start();
    }
    static void Acabar()
    {
        sair = true;
        Thread.Sleep(1500); // se a Steam travar na saida, este processo nao pode ficar para tras
        Process.GetCurrentProcess().Kill();
    }

    // ---------------------------------------------------------------- pacotes
    static void DoCoop(Par x)
    {
        var de = new IPEndPoint(IPAddress.Any, 0);
        while (!sair && !x.fim)
        {
            try
            {
                byte[] p = x.udp.Receive(ref de);
                uint c = x.con;
                if (c != 0 && de.Equals(coop) && SteamAPI_ISteamNetworkingSockets_SendMessageToConnection(rede, c, p, (uint)p.Length, MODO, IntPtr.Zero) == 1) x.enviados++;
            }
            catch { if (!sair && !x.fim) Thread.Sleep(1); }
        }
    }
    static readonly IntPtr[] chegou = new IntPtr[64];
    static void DaSteam()
    {
        foreach (Par x in pares)
        {
            if (x.con == 0) continue;
            int n = SteamAPI_ISteamNetworkingSockets_ReceiveMessagesOnConnection(rede, x.con, chegou, chegou.Length);
            for (int i = 0; i < n; i++)
            {
                IntPtr m = chegou[i];
                try
                {
                    int tam = Marshal.ReadInt32(m, 8); // SteamNetworkingMessage_t: dados, tamanho (8)
                    if (tam <= 0 || tam > 65507) continue;
                    byte[] b = new byte[tam];
                    Marshal.Copy(Marshal.ReadIntPtr(m), b, 0, tam);
                    x.visto = rel.ElapsedMilliseconds; x.recebidos++;
                    x.udp.Send(b, tam, coop);
                }
                catch (SocketException) { }
                finally { SteamAPI_SteamNetworkingMessage_t_Release(m); }
            }
        }
    }

    // ---------------------------------------------------------------- ligacao
    static void Desligar(uint con, int motivo, string texto) { if (con != 0) SteamAPI_ISteamNetworkingSockets_CloseConnection(rede, con, motivo, texto, false); }
    // motivos proprios (1001 a 1004 viajam ate o outro lado): 1 = demorou demais, 2 = ligou mas nada chegou, 1003 = fora da sala, 1004 = cheia
    static void Cuidar(long agora)
    {
        // quem bateu na porta: so entra se estiver na minha sala. O aviso da sala pode chegar depois da ligacao, por isso espera um pouco
        for (int i = esperando.Count - 1; i >= 0; i--)
        {
            Espera w = esperando[i];
            if (hospedando && NaSala(w.id) && (Achar(w.id) != null || pares.Length < CONVIDADOS)) { esperando.RemoveAt(i); Receber(w.con, w.id); }
            else if (agora - w.em > 8000) { esperando.RemoveAt(i); Desligar(w.con, 1003, "fora da sala"); Dizer("log recusei quem nao esta na sala"); }
        }
        foreach (Par x in pares) CuidarDe(x, agora);
    }
    static void CuidarDe(Par x, long agora)
    {
        if (x.con != 0)
        {
            bool ha = SteamAPI_ISteamNetworkingSockets_GetConnectionInfo(rede, x.con, info);
            int e = ha ? Marshal.ReadInt32(info, 176) : 0, motivo = 0;
            if (e != x.estado) { x.estado = e; if (e == 3) { x.abertaEm = x.visto = agora; } }
            if (e == 0 || e == 4 || e == 5) motivo = ha && Marshal.ReadInt32(info, 180) != 0 ? Marshal.ReadInt32(info, 180) : 5001;
            else if (!hospedando && e != 3 && agora - x.abriu > 20000) motivo = 1;
            else if (!hospedando && e == 3 && agora - x.visto > 8000) motivo = 2;
            if (e == 3 && x.recebidos > 0 && agora - x.abertaEm > 6000 && agora - x.visto < 3000) { x.tentativas = 0; x.motivo = 0; }
            if (motivo != 0)
            {
                string t = ha ? Texto(new IntPtr(info.ToInt64() + 184)) : "";
                Dizer("log " + Qual(x) + "caiu no estado " + e + ", motivo " + motivo + (x.rele ? ", so servidor" : ", com caminho direto") + ", enviados " + x.enviados + ", recebidos " + x.recebidos + (t.Length > 0 && t.Length < 100 ? ", " + Regex.Replace(t, @"[0-9a-fA-F:.]{7,}", "*") : ""));
                Desligar(x.con, motivo < 3 ? 1000 + motivo : 1000, "de novo");
                x.con = 0; x.estado = 0; x.motivo = motivo; x.rele = !x.rele; x.tentativas++;
                x.proxima = agora + (x.tentativas < 6 ? 1000 : 6000);
            }
        }
        if (!hospedando && x.con == 0 && agora >= x.proxima && NaSala(x.id))
        {
            // k_ESteamNetworkingConfig_P2P_Transport_ICE_Enable (104, inteiro) = 0: so pelos servidores
            byte[] op = new byte[16]; op[0] = 104; op[4] = 1;
            x.abriu = agora; x.enviados = x.recebidos = 0; x.estado = 1;
            x.con = SteamAPI_ISteamNetworkingSockets_ConnectP2P(rede, x.quem, VIA, x.rele ? 1 : 0, x.rele ? op : null);
            Dizer("log " + Qual(x) + "ligando, tentativa " + (x.tentativas + 1) + (x.rele ? ", so servidor" : ", com caminho direto"));
            if (x.con == 0) { x.motivo = 5002; x.tentativas++; x.rele = !x.rele; x.proxima = agora + 5000; }
        }
        string s = "ligacao " + x.id + " " + x.estado + " " + x.motivo + " " + (x.tentativas + 1) + " " + (x.recebidos > 0 && agora - x.visto < 3000 ? 1 : 0);
        if (s != x.ligacao) { x.ligacao = s; Dizer(s); }
    }
    static string Qual(Par x) { return pares.Length < 2 ? "" : "conv " + (Array.IndexOf(pares, x) + 1) + ": "; } // no registro, sem o numero da conta
    static void Receber(uint con, ulong id)
    {
        Ligar(id);
        Par x = Achar(id);
        if (x == null) { Desligar(con, 1004, "sala cheia"); return; }
        if (x.con != 0 && x.con != con) Desligar(x.con, 1000, "trocou"); // o convidado comecou outra: a antiga nao vale mais
        int r = SteamAPI_ISteamNetworkingSockets_AcceptConnection(rede, con);
        x.tentou = true; x.enviados = x.recebidos = 0; x.estado = 1; x.abriu = rel.ElapsedMilliseconds; x.con = r == 1 ? con : 0;
        Dizer("log " + Qual(x) + "aceitei a ligacao" + (r == 1 ? "" : ", resultado " + r));
        if (r != 1) Desligar(con, 1000, "nao aceitou");
    }
    static void Escutar(bool sim)
    {
        if (sim && escuta == 0) escuta = SteamAPI_ISteamNetworkingSockets_CreateListenSocketP2P(rede, VIA, 0, IntPtr.Zero);
        else if (!sim && escuta != 0) { SteamAPI_ISteamNetworkingSockets_CloseListenSocket(rede, escuta); escuta = 0; }
    }

    // cada um escreve na sala em que passo esta. Assim o registro de um PC conta tambem o que acontece no outro, mesmo sem ligacao
    static string meuPasso = "", exe = "-"; static long passoEm = -10000;
    static void Passos(long agora)
    {
        if (sala == 0) { meuPasso = ""; foreach (Par y in pares) y.passo = ""; return; }
        string m = "4p18 " + (hospedando ? "h" : "c") + " exe:" + exe;
        foreach (Par y in pares) m += " | e" + y.estado + " m" + y.motivo + " n" + (y.tentativas + 1) + (y.rele ? " servidor" : " direto") + " env" + (y.enviados > 0 ? 1 : 0) + " rec" + (y.recebidos > 0 && agora - y.visto < 3000 ? 1 : 0);
        if (m != meuPasso && agora - passoEm >= 1000) { passoEm = agora; meuPasso = m; SteamAPI_ISteamMatchmaking_SetLobbyMemberData(salas, sala, "p", m); }
        foreach (Par y in pares)
        {
            string d = Texto(SteamAPI_ISteamMatchmaking_GetLobbyMemberData(salas, sala, y.id, "p"));
            if (d != y.passo && d.Length < 300) { y.passo = d; if (d.Length > 0) Dizer("dele " + y.id + " " + d); }
        }
    }

    // ---------------------------------------------------------------- sala
    static bool NaSala(ulong id)
    {
        if (sala == 0) return false;
        int n = SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(salas, sala);
        for (int i = 0; i < n; i++) if (SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex(salas, sala, i) == id) return true;
        return false;
    }
    static void Ligar(ulong id)
    {
        if (Achar(id) != null) return;
        if (!hospedando) SoltarTodos();
        else if (pares.Length >= CONVIDADOS) return;
        long a = rel.ElapsedMilliseconds;
        var x = new Par { id = id, quem = Quem(id), visto = a, entrou = a };
        x.udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        try { x.udp.Client.IOControl(-1744830452, new byte[] { 0 }, null); } catch { }
        try { x.udp.Client.ReceiveBufferSize = 1 << 20; } catch { }
        x.porta = ((IPEndPoint)x.udp.Client.LocalEndPoint).Port;
        var l = new List<Par>(pares); l.Add(x); pares = l.ToArray();
        var t = new Thread(delegate() { DoCoop(x); });
        t.IsBackground = true; t.Priority = ThreadPriority.AboveNormal; t.Start();
        x.nome = Nome(id);
        Dizer("parceiro " + (hospedando ? "h " : "c ") + id + " " + x.porta + " " + x.nome);
    }
    static void Soltar(Par x)
    {
        var l = new List<Par>(pares); l.Remove(x); pares = l.ToArray();
        uint c = x.con; x.con = 0; Desligar(c, 1000, "saiu");
        x.fim = true; try { x.udp.Close(); } catch { }
    }
    static void SoltarTodos() { foreach (Par x in pares) Soltar(x); }
    static void Fechar()
    {
        SoltarTodos();
        foreach (Espera w in esperando) Desligar(w.con, 1000, "fechou");
        esperando.Clear();
        Escutar(false);
        if (sala != 0) SteamAPI_ISteamMatchmaking_LeaveLobby(salas, sala);
        sala = dono = entrando = voltarA = 0; hospedando = criando = false; convidar.Clear();
    }
    static bool Entrar(ulong l)
    {
        if (l == 0 || l == sala || l == entrando) return false;
        ulong d = dono;
        Fechar(); // so se entra numa sala saindo da outra
        dono = d; entrando = l; entrandoEm = rel.ElapsedMilliseconds;
        SteamAPI_ISteamMatchmaking_JoinLobby(salas, l);
        return true;
    }
    // o jogador escolheu esta sala (as outras entradas sao a volta sozinha para o mesmo anfitriao)
    static void Aceitar(ulong l) { ulong d = dono; dono = 0; if (Entrar(l)) Dizer("entrando"); else dono = d; }
    static void Convidar()
    {
        if (sala == 0 || !hospedando) return;
        foreach (ulong id in convidar) Dizer((SteamAPI_ISteamMatchmaking_InviteUserToLobby(salas, sala, id) ? "enviado " : "naoenviado ") + id);
        convidar.Clear();
    }

    static void Pedido(string s)
    {
        string[] p = s.Split(' ');
        ulong id = 0; if (p.Length > 1) ulong.TryParse(p[1], out id);
        if (p[0] == "exe") { exe = p.Length > 1 ? p[1] : "-"; return; }
        Dizer("log pedido: " + p[0]);
        if (p[0] == "hospedar" || p[0] == "convidar")
        {
            if (!hospedando) { Fechar(); hospedando = true; criandoEm = -100000; Escutar(true); }
            if (p[0] == "convidar" && id != 0 && !convidar.Contains(id)) convidar.Add(id);
            Convidar();
        }
        else if (p[0] == "entrar") Aceitar(id);
        else if (p[0] == "voltar" && id != 0) { Fechar(); dono = id; }
        else if (p[0] == "fechar") Fechar();
    }

    // avisos da Steam. Alguns chegam duas vezes (como aviso e como resposta), por isso tratar de novo nao pode mudar nada
    static void Tratar(int qual, IntPtr d, bool falhou)
    {
        if (qual == 513) // LobbyCreated_t: resultado, sala (8)
        {
            if (!criando) return;
            criando = false;
            ulong l = falhou || Marshal.ReadInt32(d) != 1 ? 0 : (ulong)Marshal.ReadInt64(d, 8);
            if (l == 0) { Dizer("falhou criar"); return; }
            if (!hospedando) { SteamAPI_ISteamMatchmaking_LeaveLobby(salas, l); return; }
            sala = l;
            SteamAPI_ISteamMatchmaking_SetLobbyData(salas, l, MARCA, SELO);
            SteamAPI_ISteamMatchmaking_SetLobbyData(salas, l, QUEM, eu.ToString());
            Dizer("sala " + l);
            Convidar();
        }
        else if (qual == 504) // LobbyEnter_t: sala, permissoes (8), trancada (12), resposta (16)
        {
            if (entrando == 0)
            {
                // entrei numa sala que o jogador ja tinha largado: sai, senao o outro fica esperando quem nao vem
                if (!falhou && Marshal.ReadInt32(d, 16) == 1 && (ulong)Marshal.ReadInt64(d) != sala && !criando && !hospedando) SteamAPI_ISteamMatchmaking_LeaveLobby(salas, (ulong)Marshal.ReadInt64(d));
                return;
            }
            ulong l = falhou ? 0 : (ulong)Marshal.ReadInt64(d);
            if (l != 0 && l != entrando) return;
            int r = falhou ? 5 : Marshal.ReadInt32(d, 16);
            entrando = 0;
            if (hospedando) // v120: a volta para a minha propria sala
            {
                if (r != 1 || QuemHospeda(l) != eu) { if (r == 1) SteamAPI_ISteamMatchmaking_LeaveLobby(salas, l); criandoEm = -100000; return; } // nao da mais: abre outra
                sala = l; Dizer("log voltei para a sala"); Dizer("sala " + l);
                int n = SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(salas, l); // quem entrou enquanto eu estava fora
                for (int i = 0; i < n; i++) { ulong m = SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex(salas, l, i); if (m != 0 && m != eu) Ligar(m); }
                Convidar();
                return;
            }
            if (r != 1) { Dizer("falhou " + (r == 4 ? "cheia" : r == 2 ? "sumiu" : "entrar")); return; }
            ulong dela = QuemHospeda(l);
            string selo = Texto(SteamAPI_ISteamMatchmaking_GetLobbyData(salas, l, MARCA));
            if (dela == eu || dela == 0 || selo != SELO)
            {
                SteamAPI_ISteamMatchmaking_LeaveLobby(salas, l); if (dela != 0) dono = 0; // quem hospedava acabou de sair: continua procurando a sala nova dele
                Dizer("falhou " + (selo == SELO ? "sumiu" : selo.StartsWith("2p") ? "outra2p" : "outra"));
                return;
            }
            sala = l; dono = dela;
            Ligar(dono);
        }
        else if (qual == 506) // LobbyChatUpdate_t: sala, quem mudou (8), por quem (16), o que (24)
        {
            ulong id = (ulong)Marshal.ReadInt64(d, 8);
            if (!hospedando || (ulong)Marshal.ReadInt64(d) != sala || id == eu || Marshal.ReadInt32(d, 24) != 1) return;
            Ligar(id);
        }
        else if (qual == 503) // LobbyInvite_t: quem, sala (8), jogo (16)
        {
            ulong id = (ulong)Marshal.ReadInt64(d);
            if (((ulong)Marshal.ReadInt64(d, 16) & 0xFFFFFF) == RE4) Dizer("convite " + (ulong)Marshal.ReadInt64(d, 8) + " " + Nome(id));
        }
        else if (qual == 333) // GameLobbyJoinRequested_t: o jogador aceitou o convite na Steam
        {
            Aceitar((ulong)Marshal.ReadInt64(d));
        }
        else if (qual == 1221) // SteamNetConnectionStatusChangedCallback_t: ligacao, dados dela (8), estado de antes
        {
            uint con = (uint)Marshal.ReadInt32(d);
            if (Marshal.ReadInt32(d, 8 + 176) != 1 || Marshal.ReadInt32(d, 8 + 144) == 0 || (uint)Marshal.ReadInt32(d, 8 + 144) != escuta) return; // so quem esta chegando
            ulong id = Marshal.ReadInt32(d, 8) == 16 ? (ulong)Marshal.ReadInt64(d, 8 + 8) : 0;
            for (int i = esperando.Count - 1; i >= 0; i--) if (esperando[i].id == id && esperando[i].con != con) { Desligar(esperando[i].con, 1000, "trocou"); esperando.RemoveAt(i); }
            if (esperando.Exists(delegate(Espera w) { return w.con == con; })) return;
            if (esperando.Count >= 8) { Desligar(con, 1000, "cheio"); return; }
            esperando.Add(new Espera { con = con, id = id, em = rel.ElapsedMilliseconds }); // resolvido em Cuidar
        }
    }
    static void Avisos()
    {
        SteamAPI_ManualDispatch_RunFrame(pipe);
        Aviso a;
        while (SteamAPI_ManualDispatch_GetNextCallback(pipe, out a))
        {
            try
            {
                if (a.qual != 703) { Tratar(a.qual, a.dados, false); continue; }
                // SteamAPICallCompleted_t: chamada, qual aviso (8), tamanho (12)
                int qual = Marshal.ReadInt32(a.dados, 8), tam = Marshal.ReadInt32(a.dados, 12);
                if (qual != 513 && qual != 504) continue;
                IntPtr p = Marshal.AllocHGlobal(Math.Max(tam, 64));
                try
                {
                    bool falhou;
                    bool ok = SteamAPI_ManualDispatch_GetAPICallResult(pipe, (ulong)Marshal.ReadInt64(a.dados), p, tam, qual, out falhou);
                    Tratar(qual, p, !ok || falhou);
                }
                finally { Marshal.FreeHGlobal(p); }
            }
            finally { SteamAPI_ManualDispatch_FreeLastCallback(pipe); }
        }
    }

    static ulong QuemHospeda(ulong l)
    {
        ulong q; string s = Texto(SteamAPI_ISteamMatchmaking_GetLobbyData(salas, l, QUEM));
        return ulong.TryParse(s, out q) ? q : SteamAPI_ISteamMatchmaking_GetLobbyOwner(salas, l);
    }
    static ulong SalaDe(ulong id) { JogoDele j; return SteamAPI_ISteamFriends_GetFriendGamePlayed(amigos, id, out j) && (j.jogo & 0xFFFFFF) == RE4 ? j.sala : 0; }
    // a sala de quem eu procuro. Quem foi chamado por outro convidado pode nao ser amigo de quem hospeda: acha a sala por um amigo que esta nela
    static ulong SalaDele()
    {
        ulong l = SalaDe(dono); if (l != 0) return l;
        int n = SteamAPI_ISteamFriends_GetFriendCount(amigos, 4);
        for (int i = 0; i < n; i++)
        {
            l = SalaDe(SteamAPI_ISteamFriends_GetFriendByIndex(amigos, i, 4)); if (l == 0) continue;
            if (Texto(SteamAPI_ISteamMatchmaking_GetLobbyData(salas, l, QUEM)) == dono.ToString()) return l;
            SteamAPI_ISteamMatchmaking_RequestLobbyData(salas, l); // chega logo; vale na proxima procura
        }
        return 0;
    }

    // o que se resolve sozinho: sala que caiu, parceiro que saiu, jogo do anfitriao reaberto
    static void Conferir(long agora)
    {
        if (sala != 0 && SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(salas, sala) == 0) { if (hospedando) voltarA = sala; sala = 0; Dizer("log a sala caiu"); }
        if (entrando != 0 && agora - entrandoEm > 20000) { entrando = 0; if (hospedando) criandoEm = -100000; else Dizer("falhou entrar"); }
        if (criando && agora - criandoEm > 20000) { criando = false; Dizer("falhou criar"); }
        bool fora = !SteamAPI_ISteamUser_BLoggedOn(usuario);
        if (fora != semRede) { semRede = fora; Dizer("offline " + (fora ? 1 : 0)); }
        if (hospedando && sala == 0 && entrando == 0 && !criando && agora - criandoEm > 5000 && SteamAPI_ISteamUser_BLoggedOn(usuario))
        {
            criandoEm = agora;
            if (voltarA != 0) { entrando = voltarA; voltarA = 0; entrandoEm = agora; SteamAPI_ISteamMatchmaking_JoinLobby(salas, entrando); return; }
            criando = true;
            SteamAPI_ISteamMatchmaking_CreateLobby(salas, privada ? 0 : 1, CONVIDADOS + 1); // 1 = so amigos
        }
        // fora da sala, mas com dados chegando, a partida segue (a Steam em manutencao derruba a sala, nao a conexao)
        foreach (Par x in pares)
        {
            string nome = Nome(x.id); if (nome != x.nome) { x.nome = nome; Dizer("nome " + x.id + " " + nome); }
            if (agora - Math.Max(x.visto, x.entrou) <= 10000 || NaSala(x.id)) continue;
            Soltar(x);
            Dizer("saiu " + x.id + (hospedando && !x.tentou && x.passo == "" ? " 1" : " 0"));
            if (!hospedando && sala != 0) { SteamAPI_ISteamMatchmaking_SetLobbyData(salas, sala, QUEM, "0"); SteamAPI_ISteamMatchmaking_LeaveLobby(salas, sala); sala = 0; } // so o dono da sala consegue gravar
        }
        // v120: a partida segue, mas a sala da Steam mudou (manutencao): vai para a de quem hospeda sem derrubar a ligacao, e o convite daqui volta a valer
        if (dono != 0 && !hospedando && pares.Length > 0 && entrando == 0 && agora - procureiEm > 3000 && (sala == 0 || !NaSala(dono)))
        {
            procureiEm = agora;
            ulong l = SalaDele();
            if (l != 0 && l != sala)
            {
                if (sala != 0) SteamAPI_ISteamMatchmaking_LeaveLobby(salas, sala);
                sala = 0; entrando = l; entrandoEm = agora; Dizer("log mudando de sala");
                SteamAPI_ISteamMatchmaking_JoinLobby(salas, l);
            }
        }
        if (dono != 0 && !hospedando && sala == 0 && entrando == 0 && pares.Length == 0 && agora - procureiEm > 3000)
        {
            procureiEm = agora;
            ulong l = SalaDele(); if (l != 0) Entrar(l);
        }
    }

    // amigos conectados na Steam: 3 = com sala aberta no RE4, 2 = no RE4, 1 = conectado
    static string Lista()
    {
        var l = new List<KeyValuePair<string, string>>();
        int n = SteamAPI_ISteamFriends_GetFriendCount(amigos, 4);
        for (int i = 0; i < n; i++)
        {
            ulong id = SteamAPI_ISteamFriends_GetFriendByIndex(amigos, i, 4);
            int e = SteamAPI_ISteamFriends_GetFriendPersonaState(amigos, id);
            if (id == 0 || e == 0 || e == 7) continue;
            JogoDele j; ulong s = 0; int k = 1;
            if (SteamAPI_ISteamFriends_GetFriendGamePlayed(amigos, id, out j) && (j.jogo & 0xFFFFFF) == RE4) { s = j.sala; k = s != 0 ? 3 : 2; }
            string nome = Nome(id);
            if (!foto.ContainsKey(id) && foto.Count < 80) { foto[id] = 0; querFoto.Enqueue(id); }
            l.Add(new KeyValuePair<string, string>((9 - k) + nome.ToLowerInvariant(),
                "{\"i\":\"" + id + "\",\"n\":\"" + SteamPonte.Aspas(nome) + "\",\"s\":" + k + ",\"l\":\"" + (s != 0 ? s.ToString() : "") + "\"}"));
        }
        l.Sort(delegate(KeyValuePair<string, string> a, KeyValuePair<string, string> b) { return string.CompareOrdinal(a.Key, b.Key); });
        var sb = new StringBuilder("[");
        for (int i = 0; i < l.Count && i < 200; i++) { if (i > 0) sb.Append(','); sb.Append(l[i].Value); }
        return sb.Append(']').ToString();
    }

    // nome curto do servidor da Valve: gru, eze, scl...
    static string Lugar(uint p)
    {
        string s = "" + (char)(p >> 16 & 255) + (char)(p >> 8 & 255) + (char)(p & 255) + (p >> 24 != 0 ? ((char)(p >> 24)).ToString() : "");
        return Regex.IsMatch(s, @"^\w{3,4}\z") ? s : "?";
    }
    // o servidor da Steam mais perto deste PC, pelo que a propria Steam ja mediu. true = ja ha medida
    static bool MaisPerto()
    {
        var l = new uint[Math.Max(1, SteamAPI_ISteamNetworkingUtils_GetPOPCount(util))];
        int n = SteamAPI_ISteamNetworkingUtils_GetPOPList(util, l, l.Length), melhor = int.MaxValue; uint qual = 0;
        for (int i = 0; i < n; i++) { int ms = SteamAPI_ISteamNetworkingUtils_GetDirectPingToPOP(util, l[i]); if (ms >= 0 && ms < melhor) { melhor = ms; qual = l[i]; } }
        if (qual != 0) Dizer("perto " + Lugar(qual) + " " + melhor);
        return qual != 0;
    }
    // por onde a conversa com o parceiro esta indo: direto entre os dois PCs ou por um servidor da Valve, e o ping medido pela Steam
    static readonly IntPtr info = Marshal.AllocHGlobal(1024), rapido = Marshal.AllocHGlobal(256);
    static void Rota(Par x)
    {
        if (x.con == 0 || !SteamAPI_ISteamNetworkingSockets_GetConnectionInfo(rede, x.con, info) || Marshal.ReadInt32(info, 176) != 3) return; // 3 = conectada
        if (SteamAPI_ISteamNetworkingSockets_GetConnectionRealTimeStatus(rede, x.con, rapido, 0, IntPtr.Zero) != 1) return;
        uint meio = (uint)Marshal.ReadInt32(info, 172), dele = (uint)Marshal.ReadInt32(info, 168);
        Dizer("rota " + x.id + " " + (meio != 0 ? Lugar(meio) : "direta") + " " + (dele != 0 ? Lugar(dele) : "-") + " " + Marshal.ReadInt32(rapido, 4));
    }

    static void Laco()
    {
        long avisos = -1000, conferi = -10000, listei = -10000, contei = 0;
        string lista = ""; int estadoRede = -9999; bool perto = false; long rotei = -10000, cuidei = 0, fotos = 0;
        while (!sair)
        {
            long agora = rel.ElapsedMilliseconds;
            DaSteam();
            if (agora - avisos >= 30)
            {
                avisos = agora;
                Avisos();
                while (true)
                {
                    string s = null;
                    lock (pedidos) if (pedidos.Count > 0) s = pedidos.Dequeue();
                    if (s == null) break;
                    Pedido(s); conferi = -10000;
                }
            }
            if (agora - cuidei >= 100) { cuidei = agora; Cuidar(agora); }
            if (agora - conferi >= 1000) { conferi = agora; Conferir(agora); Passos(agora); }
            // com a partida andando a lista de amigos so interessa a quem hospeda e ainda tem lugar, e de 10 em 10 s: ela atrasaria os pacotes
            int q = pares.Length;
            if (agora - listei >= 3000 && (q == 0 || hospedando && q < CONVIDADOS && agora - listei >= 10000))
            {
                listei = agora;
                string l = Lista();
                if (l != lista) { lista = l; Dizer("amigos " + l); }
            }
            if (q == 0 && agora - fotos >= 250) { fotos = agora; Foto(); }
            if (agora - contei >= 5000)
            {
                contei = agora;
                int e = SteamAPI_ISteamNetworkingUtils_GetRelayNetworkStatus(util, IntPtr.Zero); // 100 = pronta
                if (e != estadoRede) { estadoRede = e; Dizer("rede " + e); }
                if (!perto && q == 0 && e == 100) perto = MaisPerto();
            }
            if (q > 0 && agora - rotei >= 5000) { rotei = agora; foreach (Par x in pares) Rota(x); }
            Thread.Sleep(q > 0 ? 1 : 15);
        }
    }
}

static class SteamPonte
{
    public static bool Ativa { get { return papel != ""; } }   // a conexao de agora e pela Steam
    static string papel = "";                  // h = hospedo, c = convidado
    static ulong anfitriao;                    // para voltar sozinho depois de reabrir o jogo
    static Process filho;
    static int pidJogo;
    static long tentar;
    static string estado = "espera", motivo = "", eu = "", amigos = "[]", falha = "", falhaDe = "", conviteDe = "", conviteSala = "", ultimo = "";
    static bool salaAberta, entrando, offline;
    static int redeSteam = 100;                // 100 = pronta; menor = a Steam ainda nao chegou aos servidores dela
    static string exeDito = "";
    class Gente { public string id, nome = "", rota = "", dita = ""; public int porta, cx, mt, tn = 1, mtDele, tnDele = 1; public bool chega; public long rotaEm = -100000; }
    static readonly List<Gente> gente = new List<Gente>(); // quem esta na sala comigo: os convidados, ou quem hospeda
    static Gente Um(string id) { return gente.Find(delegate(Gente g) { return g.id == id; }); }
    // convidado: quem hospeda saiu da sala (a volta e sozinha, mas o menu tem que dizer), ou ja foram varias tentativas sem conseguir
    const long NUNCA = long.MinValue;
    static long soDesde = NUNCA;            // desde quando estou sozinho na sala de alguem
    public static string Porque { get { return papel != "c" || estado != "pronto" ? "" : gente.Count == 0 ? soDesde != NUNCA && rel.ElapsedMilliseconds - soDesde > 6000 ? "saiu" : "" : gente[0].tn >= 4 && !gente[0].chega ? "falhou" : ""; } }
    public static bool ParceiroNaSala { get { return papel != "" && gente.Count > 0; } }
    static readonly StringBuilder fotos = new StringBuilder(); static int nFotos, fotosGravadas; static long fotosEm;
    static volatile string salaPedida = "";    // convite aceito com o jogo fechado: a Steam abre o jogo com +connect_lobby
    static readonly Queue<KeyValuePair<Process, string>> ouvi = new Queue<KeyValuePair<Process, string>>();
    static readonly Stopwatch rel = Stopwatch.StartNew();
    static string gravado = "";
    static readonly Regex dePedido = new Regex("\"(a|id)\"\\s*:\\s*\"(\\w*)\"");

    static string T(string pt, string en) { return RE4Coop.En ? en : pt; }
    public static string Aspas(string s)
    {
        var sb = new StringBuilder();
        foreach (char c in s) { if (c == '"' || c == '\\') sb.Append('\\').Append(c); else if (c < 32) sb.Append(' '); else sb.Append(c); }
        return sb.ToString();
    }

    static void Mandar(string s)
    {
        try { if (filho != null) { filho.StandardInput.WriteLine(s); filho.StandardInput.Flush(); } } catch { }
    }
    static void Abrir(string jogo, int porta)
    {
        string dll = Path.Combine(jogo, "steam_api64.dll");
        if (!File.Exists(dll)) { estado = "erro"; motivo = "dll"; return; }
        var i = new ProcessStartInfo(System.Reflection.Assembly.GetExecutingAssembly().Location, "--steam \"" + dll + "\" " + pidJogo + " " + porta
            + (Environment.GetEnvironmentVariable("RE4COOP_SALA_PRIVADA") == "1" ? " privada" : ""));
        i.UseShellExecute = false; i.CreateNoWindow = true; i.RedirectStandardInput = i.RedirectStandardOutput = i.RedirectStandardError = true;
        i.StandardOutputEncoding = new UTF8Encoding(false);
        i.WorkingDirectory = Path.GetTempPath();
        Process p = Process.Start(i);
        p.ErrorDataReceived += delegate { }; p.BeginErrorReadLine(); // a dll da Steam escreve avisos dela, com o numero da conta: nao vao para a janela
        filho = p; estado = "abrindo"; motivo = "";
        var t = new Thread(delegate()
        {
            try { string s; while ((s = p.StandardOutput.ReadLine()) != null) if (s.StartsWith("@")) lock (ouvi) ouvi.Enqueue(new KeyValuePair<Process, string>(p, s.Substring(1))); } catch { }
            lock (ouvi) ouvi.Enqueue(new KeyValuePair<Process, string>(p, "fim"));
        });
        t.IsBackground = true; t.Start();
    }
    static void LerConvite(int pid)
    {
        var t = new Thread(delegate()
        {
            try
            {
                using (var b = new System.Management.ManagementObjectSearcher("SELECT CommandLine FROM Win32_Process WHERE ProcessId=" + pid))
                    foreach (System.Management.ManagementBaseObject o in b.Get())
                    {
                        Match m = Regex.Match((o["CommandLine"] as string) ?? "", @"\+connect_lobby\s+""?(\d{1,20})");
                        if (m.Success) salaPedida = m.Groups[1].Value;
                    }
            }
            catch { }
        });
        t.IsBackground = true; t.Start();
    }

    // o jogador escolheu outro jeito (IP) ou desconectou
    public static void Parar()
    {
        if (papel == "" && !entrando) return;
        Mandar("fechar"); Limpar();
    }
    static void Limpar() { gente.Clear(); papel = ""; anfitriao = 0; salaAberta = entrando = false; }

    // chamada no laco do programa. Devolve o modo novo ("hospedar", "entrar", "parado") quando a Steam muda a conexao, ou null
    public static string Passo(string jogo, string data, int porta)
    {
        long agora = rel.ElapsedMilliseconds;
        string novo = null;
        int pid = Diagnostico.JogoAberto ? Diagnostico.Pid : 0;
        if (pid != pidJogo) { pidJogo = pid; tentar = 0; salaPedida = ""; conviteSala = ""; if (pid != 0) LerConvite(pid); }
        string m = Diagnostico.Meu;
        // so depois que o mod deu sinal: o jogo ja se entendeu com a Steam
        if (filho == null && pid != 0 && (m == "menu" || m == "jogando" || m == "erro") && agora >= tentar)
        {
            tentar = agora + 20000;
            try { Abrir(jogo, porta); } catch (Exception e) { estado = "erro"; motivo = "outro"; Diagnostico.Anotar("Steam: nao abriu, " + e.GetType().Name); }
        }

        string arq = Path.Combine(data, "steam_pedido.json");
        if (File.Exists(arq))
        {
            string a = "", id = "";
            try
            {
                foreach (Match x in dePedido.Matches(File.ReadAllText(arq))) if (x.Groups[1].Value == "a") a = x.Groups[2].Value; else id = x.Groups[2].Value;
                File.Delete(arq);
            }
            catch { a = ""; }
            if (!Regex.IsMatch(id, @"^\d{0,20}\z")) a = "";
            if (a != "") falha = "";
            if (a == "recusar") conviteSala = "";
            else if (estado == "pronto" && (a == "hospedar" || a == "convidar"))
            {
                if (papel != "h") novo = Hospedar();
                Mandar(a == "convidar" ? "convidar " + id : "hospedar");
            }
            else if (estado == "pronto" && a == "entrar" && id != "") { conviteSala = ""; Mandar("entrar " + id); }
        }
        while (true)
        {
            KeyValuePair<Process, string> x;
            lock (ouvi) { if (ouvi.Count == 0) break; x = ouvi.Dequeue(); }
            if (x.Key != filho) continue;
            string n = Ouvir(x.Value, agora);
            if (n != null) novo = n;
        }
        if (papel != "c" || gente.Count > 0 || estado != "pronto") soDesde = NUNCA; else if (soDesde == NUNCA) soDesde = agora;
        if (estado == "pronto")
        {
            string e = m + "/" + Diagnostico.Lig;
            if (e != exeDito) { exeDito = e; Mandar("exe " + e); }
            // sala da Steam aberta e a Rede parada: ninguem conseguiria entrar
            if (papel == "h" && novo == null && !Rede.Hospedando) { Rede.Hospedar(); Diagnostico.Anotar("Steam: voltou a hospedar"); novo = "hospedar"; }
            // o convidado tem que estar mandando para o processo da Steam. Se alguma coisa mudou o destino, conserta e anota
            if (papel == "c" && gente.Count > 0 && novo == null && (Rede.Hospedando || !Rede.VaiPara(gente[0].porta)))
            {
                Rede.Entrar(new IPEndPoint(IPAddress.Loopback, gente[0].porta));
                Diagnostico.Anotar("Steam: destino consertado"); novo = "entrar";
            }
        }
        if (nFotos != fotosGravadas && agora - fotosEm > 1000)
        {
            fotosEm = agora; fotosGravadas = nFotos;
            Disco.Depois(Path.Combine(data, "steam_fotos.json"), new UTF8Encoding(false).GetBytes("{" + fotos.ToString() + "}"));
        }
        Gravar(data);
        return novo;
    }

    static string Hospedar()
    {
        Limpar(); papel = "h";
        Rede.Hospedar(); // ja hospedando por IP, continua a mesma sessao
        Console.WriteLine(T("Steam: abrindo a sala para ate 3 amigos.", "Steam: opening the room for up to 3 friends."));
        return "hospedar";
    }
    static string perto = "";
    static string Cidade(string c)
    {
        switch (c.Substring(0, Math.Min(3, c.Length)))
        {
            case "gru": return "Sao Paulo"; case "eze": return "Buenos Aires"; case "scl": return "Santiago"; case "lim": return "Lima"; case "bog": return "Bogota";
            case "iad": return "Virginia"; case "atl": return "Atlanta"; case "ord": return "Chicago"; case "dfw": return "Dallas"; case "lax": return "Los Angeles"; case "sea": return "Seattle"; case "mia": return "Miami";
            case "mad": return "Madrid"; case "par": return "Paris"; case "lhr": return "London"; case "fra": return "Frankfurt"; case "ams": return "Amsterdam"; case "sto": return "Stockholm"; case "waw": return "Warsaw"; case "vie": return "Vienna"; case "hel": return "Helsinki";
        }
        return c.ToUpperInvariant();
    }
    static string Ouvir(string s, long agora)
    {
        string[] p = s.Split(new[] { ' ' }, 5); Gente g;
        switch (p[0])
        {
            case "pronto":
                estado = "pronto"; motivo = ""; eu = s.Substring(p[0].Length + p[1].Length + p[2].Length + 3);
                Console.WriteLine(T("Steam: pronta. Convide pelo F10, na aba Conexao.", "Steam: ready. Invite from F10, Connection tab."));
                Diagnostico.Anotar("Steam pronta"); exeDito = "";
                if (salaPedida != "") { Mandar("entrar " + salaPedida); salaPedida = ""; }
                else if (papel == "h") Mandar("hospedar");
                else if (papel == "c") Mandar("voltar " + anfitriao);
                break;
            case "erro": estado = "erro"; motivo = p[1]; Diagnostico.Anotar("Steam: erro " + p[1]); break;
            case "fim":
                int saida = -1; try { filho.WaitForExit(500); saida = filho.ExitCode; } catch { }
                Diagnostico.Anotar("Steam: processo fechou, codigo " + saida);
                filho.Dispose(); filho = null; salaAberta = entrando = false; gente.Clear();
                if (estado != "erro") estado = "espera";
                tentar = agora + (estado == "erro" ? 20000 : 3000);
                break;
            case "sala":
                salaAberta = true; if (falha == "criar") falha = "";
                Console.WriteLine(T("Steam: sala aberta.", "Steam: room open."));
                Diagnostico.Anotar("Steam: sala aberta");
                break;
            case "entrando":
                bool havia = papel != "";
                Limpar(); entrando = true; falha = ""; conviteSala = "";
                if (!havia) break;
                Rede.Parar();
                return "parado";
            case "parceiro":
                entrando = false; falha = ""; conviteSala = "";
                if (p[1] == "c") gente.Clear();
                gente.RemoveAll(delegate(Gente y) { return y.id == p[2]; });
                gente.Add(new Gente { id = p[2], porta = int.Parse(p[3]), nome = p[4] });
                Console.WriteLine(T("Steam: na sala com ", "Steam: in the room with ") + p[4]);
                Diagnostico.Anotar("Steam: parceiro na sala, " + gente.Count);
                if (p[1] != "c") break; // hospedando, a Rede reconhece cada um pelo aperto de mao de sempre
                papel = "c"; anfitriao = ulong.Parse(p[2]); salaAberta = false;
                Rede.Entrar(new IPEndPoint(IPAddress.Loopback, int.Parse(p[3])));
                return "entrar";
            case "saiu":
                g = Um(p[1]); if (papel == "c") soDesde = agora - 10000;
                if (p[2] == "1" && g != null) { falha = "bateu"; falhaDe = g.nome; }
                gente.RemoveAll(delegate(Gente y) { return y.id == p[1]; });
                Diagnostico.Anotar("Steam: alguem saiu da sala, ficaram " + gente.Count);
                break;
            case "falhou":
                if (entrando || papel == "h") falha = p[1]; // a volta sozinha tenta de novo sem avisar
                entrando = false; Diagnostico.Anotar("Steam: falhou " + p[1]);
                break;
            case "nome": g = Um(p[1]); if (g != null) g.nome = s.Substring(p[0].Length + p[1].Length + 2); break;
            case "convite": conviteSala = p[1]; conviteDe = s.Substring(p[0].Length + p[1].Length + 2); break;
            case "enviado": ultimo = p[1] + ":ok"; Diagnostico.Anotar("Steam: convite enviado"); break;
            case "naoenviado": ultimo = p[1] + ":nao"; Diagnostico.Anotar("Steam: convite nao saiu"); break;
            case "amigos": amigos = s.Substring(7); break;
            case "perto": // rede da Steam: so informa, quem escolhe o caminho e ela
                perto = Cidade(p[1]) + " (" + p[2] + " ms)";
                Console.WriteLine(T("Steam: servidor mais perto deste PC: ", "Steam: closest server to this PC: ") + perto);
                Diagnostico.Anotar("Steam: servidor mais perto " + p[1] + ", " + p[2] + " ms");
                break;
            case "rota": // quem, por onde, servidor dele, ping
                g = Um(p[1]); if (g == null) break;
                g.rota = p[2];
                string por = p[2] == "direta" ? T("direto entre os dois PCs", "direct between the two PCs") : T("pelo servidor da Steam em ", "through the Steam server in ") + Cidade(p[2]);
                if (p[2] != g.dita) { g.dita = p[2]; g.rotaEm = -100000; Console.WriteLine("Steam: " + g.nome + ": " + por + ", " + p[4] + " ms"); }
                if (agora - g.rotaEm >= 60000) { g.rotaEm = agora; Diagnostico.Anotar("Steam: rota " + Num(g) + " " + p[2] + ", servidor dele " + p[3] + ", " + p[4] + " ms"); }
                break;
            case "ligacao": // quem, estado (1 e 2 ligando, 3 ligada), ultimo motivo de queda, tentativa, dados chegando
                g = Um(p[1]); if (g == null) break;
                string[] resto = p[4].Split(' ');
                g.cx = int.Parse(p[2]); g.mt = int.Parse(p[3]); g.tn = int.Parse(resto[0]); g.chega = resto[1] == "1";
                Diagnostico.Anotar("Steam: ligacao " + Num(g) + " " + p[2] + " " + p[3] + " " + p[4]);
                break;
            case "dele":
                g = Um(p[1]); if (g == null) break;
                // o convidado tem uma ligacao so: o motivo que ele ve aparece tambem para quem hospeda
                Match md = papel == "h" ? Regex.Match(s, @"\| e\d+ m(\d{1,5}) n(\d{1,5})") : Match.Empty;
                g.mtDele = md.Success ? int.Parse(md.Groups[1].Value) : 0; g.tnDele = md.Success ? int.Parse(md.Groups[2].Value) : 1;
                Diagnostico.Anotar("Steam: ele " + Num(g) + ": " + s.Substring(p[0].Length + p[1].Length + 2)); break;
            case "foto":
                if (nFotos++ > 0) fotos.Append(',');
                fotos.Append('"').Append(p[1]).Append("\":\"").Append(p[2]).Append('"');
                break;
            case "offline": offline = p[1] == "1"; Diagnostico.Anotar("Steam: " + (offline ? "sem rede" : "com rede")); break;
            case "rede": int.TryParse(p[1], out redeSteam); Diagnostico.Anotar("Steam: " + s); break;
            case "log": Diagnostico.Anotar("Steam: " + s); break;
        }
        return null;
    }

    static int Num(Gente g) { return gente.IndexOf(g) + 1; } // no registro vai a ordem na sala, nunca o numero da conta
    static void Gravar(string data)
    {
        var ps = new StringBuilder();
        foreach (Gente g in gente)
            ps.Append(ps.Length > 0 ? "," : "").Append("{\"n\":\"").Append(Aspas(g.nome)).Append("\",\"cx\":").Append(g.cx).Append(",\"mt\":").Append(g.mt != 0 || g.chega ? g.mt : g.mtDele).Append(",\"tn\":").Append(Math.Max(g.tn, g.chega ? 1 : g.tnDele))
              .Append(",\"rx\":").Append(g.chega ? "true" : "false").Append(",\"rota\":\"").Append(g.rota == "" || g.rota == "direta" ? g.rota : Cidade(g.rota)).Append("\"}");
        string j = "{\"e\":\"" + estado + "\",\"m\":\"" + motivo + "\",\"eu\":\"" + Aspas(eu) + "\",\"papel\":\"" + papel + "\",\"sala\":" + (salaAberta ? "true" : "false")
            + ",\"entrando\":" + (entrando ? "true" : "false") + ",\"ps\":[" + ps + "],\"f\":\"" + falha + "\",\"fn\":\"" + Aspas(falhaDe) + "\",\"off\":" + (offline ? "true" : "false") + ",\"rd\":" + redeSteam + ",\"pq\":\"" + Porque + "\",\"cs\":\"" + conviteSala + "\",\"cn\":\"" + Aspas(conviteDe)
            + "\",\"perto\":\"" + perto + "\",\"nf\":" + fotosGravadas + ",\"u\":\"" + ultimo + "\",\"am\":" + amigos + "}";
        string onde = data + "|" + j;
        if (onde == gravado) return;
        gravado = onde;
        Disco.Depois(Path.Combine(data, "steam.json"), new UTF8Encoding(false).GetBytes(j));
    }
}
