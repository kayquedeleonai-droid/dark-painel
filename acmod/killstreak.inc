// ===== AC BROS: mensagens de abates, bandeiras e resumo da partida (só mensagens; nada muda no jogo) =====
// Abates seguidos sem morrer (só inimigos contam): 3, 5, 7, 10, 15 e depois a cada 5.
// Abates rápidos (até 4 s entre um e outro): double, triple, multi, monster kill.
// Quem mata alguém com 3 ou mais seguidos ganha a mensagem de "parou a sequência".
// Bandeiras: quem mata o carregador da bandeira, e capturas seguidas do mesmo jogador.
// Fim da partida: MVP, mais abates, mais dano, melhor K/D, mais bandeiras e devoluções, e mais abates por arma.
#define CF_MAXCN 256
#define CF_MULTIMS 4000
#define CF_NGUNS 9
static int cfstreak[CF_MAXCN];
static int cfmulti[CF_MAXCN];
static int cflastkill[CF_MAXCN];
static int cfkills[CF_MAXCN];
static int cfdeaths[CF_MAXCN];
static int cfgun[CF_MAXCN][CF_NGUNS];
static int cfcaps[CF_MAXCN];
static int cfreturns[CF_MAXCN];
static int cfcarrierkills[CF_MAXCN];
static int cfheadshots[CF_MAXCN];
static int cfcaprun_cn = -1, cfcaprun = 0;
static bool cfsummarydone = false;

// Som para todos: as falas que já vêm no jogo (voicecom). Toca sem posição, como as falas de rádio,
// e respeita quem desligou as falas (/voicecomsounds 0).
static void cfsound(int snd) { sendf(-1, 1, "ri2", SV_VOICECOM, snd); }

static void cfstreak_reset(int cn)
{
    if(cn < 0 || cn >= CF_MAXCN) return;
    cfstreak[cn] = 0; cfmulti[cn] = 0; cflastkill[cn] = -100000;
    cfkills[cn] = cfdeaths[cn] = cfcaps[cn] = cfreturns[cn] = cfcarrierkills[cn] = cfheadshots[cn] = 0;
    loopi(CF_NGUNS) cfgun[cn][i] = 0;
    if(cfcaprun_cn == cn) { cfcaprun_cn = -1; cfcaprun = 0; }
}
static void cfwelcome_cancel(int cn);

static void cfstreak_reset_all()
{
    loopi(CF_MAXCN) cfstreak_reset(i);
    cfcaprun_cn = -1; cfcaprun = 0;
    cfsummarydone = false;
}

static const char *cfstreak_title(int n)
{
    if(n >= 20) return "\f8is LEGENDARY";
    if(n >= 15) return "\f9is GODLIKE";
    if(n >= 10) return "\f3is UNSTOPPABLE";
    if(n >= 7) return "\fXis DOMINATING";
    if(n >= 5) return "\f3is on a RAMPAGE";
    return "\f2is on a KILLING SPREE";
}

static void cfkill(client *target, client *actor, bool tk, bool suic, int gun, bool gib, int targethasflag)
{
    int tcn = target->clientnum, acn = actor->clientnum;
    if(tcn < 0 || tcn >= CF_MAXCN || acn < 0 || acn >= CF_MAXCN) return;
    string msg;

    cfdeaths[tcn]++;
    // a vítima perde a sequência
    int lost = cfstreak[tcn];
    cfstreak[tcn] = 0; cfmulti[tcn] = 0; cflastkill[tcn] = -100000;
    if(lost >= 3)
    {
        if(!suic && !tk) formatstring(msg)("\f3[KILLSTREAK] \f5%s \f3has stopped \f5%s\f3's streak of \f5%d \f3kills!", actor->name, target->name, lost);
        else formatstring(msg)("\f3[KILLSTREAK] \f5%s\f3's streak of \f5%d \f3kills is over.", target->name, lost);
        sendservmsg(msg);
    }
    if(suic || tk) return;

    cfkills[acn]++;
    if(gun >= 0 && gun < CF_NGUNS) cfgun[acn][gun]++;
    if(gib && gun == GUN_SNIPER) cfheadshots[acn]++; // no AC, "gib" de sniper é headshot
    if(targethasflag >= 0)
    {
        cfcarrierkills[acn]++;
        formatstring(msg)("\f1[FLAG] \f5%s \f1took down the flag carrier \f5%s\f1!", actor->name, target->name);
        sendservmsg(msg);
        cfsound(S_ENEMYDOWN);
    }

    // sequência sem morrer
    int n = ++cfstreak[acn];
    if(n == 3 || n == 5 || n == 7 || n == 10 || (n >= 15 && n % 5 == 0))
    {
        formatstring(msg)("\f3[KILLSTREAK] \f5%s %s \f5with %d kills!", actor->name, cfstreak_title(n), n);
        sendservmsg(msg);
        if(n >= 5) cfsound(S_AWESOME1);
    }

    // abates rápidos
    if(sg->gamemillis - cflastkill[acn] <= CF_MULTIMS) cfmulti[acn]++;
    else cfmulti[acn] = 1;
    cflastkill[acn] = sg->gamemillis;
    const char *m = NULL;
    switch(cfmulti[acn])
    {
        case 1: break;
        case 2: m = "\f2DOUBLE KILL"; break;
        case 3: m = "\f9TRIPLE KILL"; break;
        case 4: m = "\f3MULTI KILL"; break;
        default: m = "\f8MONSTER KILL"; break;
    }
    if(m)
    {
        formatstring(msg)("\f5%s\f5: %s\f5!", actor->name, m);
        sendservmsg(msg);
        cfsound(cfmulti[acn] == 2 ? S_NICESHOT : S_AWESOME2);
    }
}

// chamado em cada evento de bandeira que deu certo (message = FM_*)
static void cfflag(int actor, int message)
{
    if(actor < 0 || actor >= CF_MAXCN || !valid_client(actor)) return;
    client &c = *clients[actor];
    string msg;
    if(message == FM_SCORE || message == FM_KTFSCORE)
    {
        cfcaps[actor]++;
        if(cfcaprun_cn == actor) cfcaprun++;
        else { cfcaprun_cn = actor; cfcaprun = 1; }
        if(cfcaprun == 3) formatstring(msg)("\f1[FLAG] \f5%s \f1scored a \f2HAT-TRICK\f1: 3 flags in a row!", c.name);
        else if(cfcaprun >= 2) formatstring(msg)("\f1[FLAG] \f5%s \f1has scored \f5%d \f1flags in a row!", c.name, cfcaprun);
        else return;
        sendservmsg(msg);
        if(cfcaprun == 3) cfsound(S_WEDIDIT);
    }
    else if(message == FM_RETURN) cfreturns[actor]++;
}

// melhor jogador numa estatística; empate fica com quem aparece primeiro
static int cfbest(const int *v)
{
    int best = -1;
    loopv(clients) if(valid_client(i) && i < CF_MAXCN && v[i] > 0 && (best < 0 || v[i] > v[best])) best = i;
    return best;
}

static void cfline(const char *label, const int *v, const char *unit)
{
    int b = cfbest(v);
    if(b < 0) return;
    string msg;
    int ul = (int)strlen(unit);
    if(v[b] == 1 && ul > 1 && unit[ul-1] == 's') ul--; // "1 kill", não "1 kills"
    formatstring(msg)("\f4%s: \f5%s \f4(%d %.*s)", label, clients[b]->name, v[b], ul, unit);
    sendservmsg(msg);
}

static void cfsummary()
{
    if(cfsummarydone) return;
    cfsummarydone = true;
    int any = 0;
    loopv(clients) if(valid_client(i) && i < CF_MAXCN) any += cfkills[i] + cfcaps[i];
    if(!any) return;
    string msg;
    sendservmsg("\f2===== \f5MATCH SUMMARY \f2=====");

    // MVP: abates + 3 por bandeira capturada + 1 por devolução + 1 por carregador abatido
    static int score[CF_MAXCN];
    loopi(CF_MAXCN) score[i] = cfkills[i] + 3*cfcaps[i] + cfreturns[i] + cfcarrierkills[i];
    int mvp = cfbest(score);
    if(mvp >= 0)
    {
        formatstring(msg)("\f2MVP: \f5%s \f2(%d kills, %d flags, %d returns)", clients[mvp]->name, cfkills[mvp], cfcaps[mvp], cfreturns[mvp]);
        sendservmsg(msg);
    }
    cfline("Most kills", cfkills, "kills");
    static int dmg[CF_MAXCN];
    loopi(CF_MAXCN) dmg[i] = 0;
    loopv(clients) if(valid_client(i) && i < CF_MAXCN) dmg[i] = clients[i]->state.enemyfire;
    cfline("Most damage", dmg, "damage");
    // melhor K/D com pelo menos 5 abates (x100 para comparar como inteiro)
    int bkd = -1, bkdv = 0;
    loopv(clients) if(valid_client(i) && i < CF_MAXCN && cfkills[i] >= 5)
    {
        int kd = cfkills[i] * 100 / (cfdeaths[i] ? cfdeaths[i] : 1);
        if(kd > bkdv) { bkdv = kd; bkd = i; }
    }
    if(bkd >= 0)
    {
        formatstring(msg)("\f4Best K/D: \f5%s \f4(%d.%02d)", clients[bkd]->name, bkdv / 100, bkdv % 100);
        sendservmsg(msg);
    }
    cfline("Most headshots", cfheadshots, "headshots");
    cfline("Most flags", cfcaps, "flags");
    cfline("Most returns", cfreturns, "returns");
    cfline("Flag carriers killed", cfcarrierkills, "kills");

    static const char *gunname[CF_NGUNS] = { "Knife", "Pistol", "Carbine", "Shotgun", "SMG", "Sniper", "Assault Rifle", "Grenade", "Akimbo" };
    static int g[CF_MAXCN];
    loopj(CF_NGUNS)
    {
        loopi(CF_MAXCN) g[i] = cfgun[i][j];
        string label;
        formatstring(label)("Most %s kills", gunname[j]);
        cfline(label, g, "kills");
    }

    // resumo pessoal: cada jogador vê só o dele
    loopv(clients) if(valid_client(i) && i < CF_MAXCN && (cfkills[i] || cfdeaths[i] || cfcaps[i]))
    {
        formatstring(msg)("\f2Your match: \f5%d \f2kills, \f5%d \f2deaths, \f5%d \f2headshots, \f5%d \f2flags, \f5%d \f2damage",
            cfkills[i], cfdeaths[i], cfheadshots[i], cfcaps[i], clients[i]->state.enemyfire);
        sendservmsg(msg, i);
    }
}
// Boas-vindas com o nome do jogador, só para ele, 4 s depois de entrar (antes disso o jogo ainda está carregando o mapa)
static int cfwelcome_at[CF_MAXCN];
static void cfwelcome_cancel(int cn) { if(cn >= 0 && cn < CF_MAXCN) cfwelcome_at[cn] = 0; }

static void cfwelcome(int cn)
{
    if(cn < 0 || cn >= CF_MAXCN) return;
    cfwelcome_at[cn] = servmillis + 4000;
    if(!cfwelcome_at[cn]) cfwelcome_at[cn] = 1;
}

// Rank igual ao do painel: pontos por minuto ativo (estatísticas que o próprio servidor guarda em
// config/servervita.cfg), só quem jogou pelo menos 10 minutos.
#define CFW_MINMINUTES 10
static double cfw_skill(const int *vs)
{
    if(vs[VS_MINUTESACTIVE] <= 0) return 0;
    double pos = vs[VS_FRAGS] * 100.0 + vs[VS_DAMAGE] * 2.0 + vs[VS_FLAGS] * 10.0;
    double neg = vs[VS_DEATHS] * 50.0 + vs[VS_FRIENDLYDAMAGE] * 3.0 + vs[VS_ANTIFLAGS] * 15.0 + vs[VS_TKS] * 100.0 + vs[VS_SUICIDES] * 100.0;
    return floor((pos - neg) / vs[VS_MINUTESACTIVE] + 0.5);
}

// Texto em config/joinmessage.txt (uma mensagem por linha, até 6). O arquivo é lido a cada entrada,
// então dá para trocar o texto sem reiniciar o servidor.
// Trocas: {name} {rank} {total} {kills} {deaths} {kd} {flags} {played} {togo}
// Linha que começa com "?ranked " só aparece para quem já está no ranking;
// "?new " só para quem ainda não está (menos de 10 minutos jogados).
static void cfwelcome_send(int cn)
{
    if(!valid_client(cn)) return;
    client *cl = clients[cn];
    static const char *padrao[] = {
        "\\fMMerry Christmas \\f5and \\f2Happy New Year \\f5from \\fMFrozen Cube\\f5, \\f2{name}\\f5!",
        "?ranked \\f5You are \\f2#{rank} \\f5of {total} \\f4| \\f0K {kills} \\f3D {deaths} \\f2K/D {kd} \\f4| \\f1{played} played",
        "?new \\f4Play {togo} more minutes to enter the ranking.",
        "\\f4Kill streaks, flag alerts and a match summary are ON.", NULL };
    char linhas[6][260]; int n = 0;
    FILE *f = fopen("config/joinmessage.txt", "r");
    if(f)
    {
        while(n < 6 && fgets(linhas[n], sizeof(linhas[n]), f))
        {
            char *e = linhas[n] + strlen(linhas[n]);
            while(e > linhas[n] && (e[-1] == '\n' || e[-1] == '\r')) *--e = 0;
            if(linhas[n][0]) n++;
        }
        fclose(f);
    }
    if(!f) for(; padrao[n] && n < 6; n++) copystring(linhas[n], padrao[n], sizeof(linhas[n]));

    // estatísticas e rank
    const vita_s *me = cl->vita;
    int vk = 0, vd = 0, vf = 0, mins = 0, rank = 0, total = 0;
    if(me)
    {
        const int *vs = me->vs;
        vk = vs[VS_FRAGS]; vd = vs[VS_DEATHS]; vf = vs[VS_FLAGS]; mins = vs[VS_MINUTESACTIVE];
        if(mins >= CFW_MINMINUTES)
        {
            double mys = cfw_skill(vs);
            int better = 0;
            enumeratekt(vitas, uchar32, k, vita_s, v,
            {
                if(v.vs[VS_MINUTESACTIVE] < CFW_MINMINUTES) continue;
                total++;
                if(&v == me) continue;
                double sk = cfw_skill(v.vs);
                if(sk > mys || (sk == mys && v.vs[VS_FRAGS] > vs[VS_FRAGS])) better++;
            });
            rank = better + 1;
        }
    }
    string t_rank, t_total, t_kills, t_deaths, t_kd, t_flags, t_played, t_togo;
    formatstring(t_rank)("%d", rank); formatstring(t_total)("%d", total);
    formatstring(t_kills)("%d", vk); formatstring(t_deaths)("%d", vd); formatstring(t_flags)("%d", vf);
    formatstring(t_kd)("%.2f", vd ? (double)vk / vd : (double)vk);
    if(mins >= 60) formatstring(t_played)("%dh%02d", mins / 60, mins % 60); else formatstring(t_played)("%d min", mins);
    formatstring(t_togo)("%d", CFW_MINMINUTES - mins > 0 ? CFW_MINMINUTES - mins : 0);
    const char *keys[] = { "{name}", "{rank}", "{total}", "{kills}", "{deaths}", "{kd}", "{flags}", "{played}", "{togo}" };
    const char *vals[] = { cl->name, t_rank, t_total, t_kills, t_deaths, t_kd, t_flags, t_played, t_togo };

    loopj(n)
    {
        const char *p = linhas[j];
        if(!strncmp(p, "?ranked ", 8)) { if(!rank) continue; p += 8; }
        else if(!strncmp(p, "?new ", 5)) { if(rank) continue; p += 5; }
        string msg; int o = 0;
        while(*p && o < MAXSTRLEN - 1)
        {
            if(p[0] == '\\' && p[1] == 'f') { msg[o++] = '\f'; p += 2; continue; } // "\f3" escrito no arquivo vira código de cor
            bool troca = false;
            loopk(9)
            {
                int kl = (int)strlen(keys[k]);
                if(!strncmp(p, keys[k], kl))
                {
                    for(const char *q = vals[k]; *q && o < MAXSTRLEN - 1; ) msg[o++] = *q++;
                    p += kl; troca = true; break;
                }
            }
            if(!troca) msg[o++] = *p++;
        }
        msg[o] = 0;
        sendservmsg(msg, cn);
    }
}

static void cfwelcome_tick()
{
    loopi(CF_MAXCN) if(cfwelcome_at[i] && servmillis - cfwelcome_at[i] >= 0)
    {
        cfwelcome_at[i] = 0;
        if(!valid_client(i)) continue;
        cfwelcome_send(i);
    }
}
// ===== fim AC BROS =====

