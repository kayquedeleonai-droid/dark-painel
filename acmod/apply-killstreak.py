"""Aplica as mensagens de sequência de abates do AC BROS no server.cpp do AssaultCube 1.3.0.2.
Uso: python3 apply-killstreak.py <pasta source/src>
Mudança mínima: um bloco de código novo e quatro chamadas (abate, troca de mapa, saída do jogador)."""
import os
import sys

src = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
p = os.path.join(src, "server.cpp")
s = open(p, encoding="latin-1").read()
if "AC BROS: mensagens de sequência" in s:
    print("já aplicado")
    sys.exit(0)
inc = open(os.path.join(here, "killstreak.inc"), encoding="utf-8").read()


def rep(old, new):
    global s
    if s.count(old) != 1:
        sys.exit("trecho não encontrado (ou repetido): " + old[:70])
    s = s.replace(old, new)


rep("void serverdamage(client *target, client *actor, int damage, int gun, bool gib, const vec &hitpush = vec(0, 0, 0))\n",
    inc + "void serverdamage(client *target, client *actor, int damage, int gun, bool gib, const vec &hitpush = vec(0, 0, 0))\n")
rep("        sendf(-1, 1, \"ri5\", gib ? SV_GIBDIED : SV_DIED, target->clientnum, actor->clientnum, actor->state.frags, gun);\n",
    "        sendf(-1, 1, \"ri5\", gib ? SV_GIBDIED : SV_DIED, target->clientnum, actor->clientnum, actor->state.frags, gun);\n"
    "        cfkill(target, actor, tk, suic);\n")
rep("void startgame(const char *newname, int newmode, int newtime, bool notify)\n{\n",
    "void startgame(const char *newname, int newmode, int newtime, bool notify)\n{\n    cfstreak_reset_all();\n")
rep("    client &c = *clients[n];\n    c.state.lastdisc = servmillis;\n",
    "    client &c = *clients[n];\n    c.state.lastdisc = servmillis;\n    cfstreak_reset(n);\n")
open(p, "w", encoding="latin-1").write(s)
print("ok")
