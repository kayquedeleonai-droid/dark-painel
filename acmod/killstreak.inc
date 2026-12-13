// ===== AC BROS: mensagens de sequência de abates (só mensagens; nada muda no jogo) =====
// Abates seguidos sem morrer (só inimigos contam): 3, 5, 7, 10, 15 e depois a cada 5.
// Abates rápidos (até 4 s entre um e outro): double, triple, multi, monster kill.
// Quem mata alguém com 3 ou mais seguidos ganha a mensagem de "parou a sequência".
#define CF_MAXCN 256
#define CF_MULTIMS 4000
static int cfstreak[CF_MAXCN];
static int cfmulti[CF_MAXCN];
static int cflastkill[CF_MAXCN];

static void cfstreak_reset(int cn)
{
    if(cn < 0 || cn >= CF_MAXCN) return;
    cfstreak[cn] = 0; cfmulti[cn] = 0; cflastkill[cn] = -100000;
}

static void cfstreak_reset_all()
{
    loopi(CF_MAXCN) cfstreak_reset(i);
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

static void cfkill(client *target, client *actor, bool tk, bool suic)
{
    int tcn = target->clientnum, acn = actor->clientnum;
    if(tcn < 0 || tcn >= CF_MAXCN || acn < 0 || acn >= CF_MAXCN) return;
    string msg;

    // a vítima perde a sequência
    int lost = cfstreak[tcn];
    cfstreak_reset(tcn);
    if(lost >= 3)
    {
        if(!suic && !tk) formatstring(msg)("\f3[KILLSTREAK] \f5%s \f3has stopped \f5%s\f3's streak of \f5%d \f3kills!", actor->name, target->name, lost);
        else formatstring(msg)("\f3[KILLSTREAK] \f5%s\f3's streak of \f5%d \f3kills is over.", target->name, lost);
        sendservmsg(msg);
    }
    if(suic || tk) return;

    // sequência sem morrer
    int n = ++cfstreak[acn];
    if(n == 3 || n == 5 || n == 7 || n == 10 || (n >= 15 && n % 5 == 0))
    {
        formatstring(msg)("\f3[KILLSTREAK] \f5%s %s \f5with %d kills!", actor->name, cfstreak_title(n), n);
        sendservmsg(msg);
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
    }
}
// ===== fim AC BROS =====

