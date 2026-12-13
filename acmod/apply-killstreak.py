"""Aplica as mensagens do AC BROS (abates, bandeiras e resumo da partida) no server.cpp do AssaultCube 1.3.0.2.
Uso: python3 apply-killstreak.py <pasta source/src>
Mudança mínima: um bloco de código novo e cinco chamadas (abate, bandeira, fim da partida, troca de mapa, saída)."""
import os
import sys

src = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
p = os.path.join(src, "server.cpp")
s = open(p, encoding="latin-1").read()
ja = "AC BROS: mensagens de abates" in s
inc = open(os.path.join(here, "killstreak.inc"), encoding="utf-8").read()


def rep(old, new):
    if ja:
        return
    global s
    if s.count(old) != 1:
        sys.exit("trecho não encontrado (ou repetido): " + old[:70])
    s = s.replace(old, new)


rep("void flagaction(int flag, int action, int actor)\n",
    inc + "void flagaction(int flag, int action, int actor)\n")
rep("        sendf(-1, 1, \"ri5\", gib ? SV_GIBDIED : SV_DIED, target->clientnum, actor->clientnum, actor->state.frags, gun);\n",
    "        sendf(-1, 1, \"ri5\", gib ? SV_GIBDIED : SV_DIED, target->clientnum, actor->clientnum, actor->state.frags, gun);\n"
    "        cfkill(target, actor, tk, suic, gun, gib, targethasflag);\n")
rep("    if(valid_client(actor))\n    {\n        client &c = *clients[actor];\n        switch(message)\n",
    "    cfflag(actor, message);\n    if(valid_client(actor))\n    {\n        client &c = *clients[actor];\n        switch(message)\n")
rep("        sg->interm = sg->gamemillis + 10000;\n        demorecord_beginintermission();\n",
    "        sg->interm = sg->gamemillis + 10000;\n        cfsummary();\n        demorecord_beginintermission();\n")
rep("void startgame(const char *newname, int newmode, int newtime, bool notify)\n{\n",
    "void startgame(const char *newname, int newmode, int newtime, bool notify)\n{\n    cfstreak_reset_all();\n")
rep("    client &c = *clients[n];\n    c.state.lastdisc = servmillis;\n",
    "    client &c = *clients[n];\n    c.state.lastdisc = servmillis;\n    cfstreak_reset(n);\n    cfwelcome_cancel(n);\n")
rep("        sendinitclient(*cl);\n        if(clientrole != CR_DEFAULT) changeclientrole(sender, clientrole, NULL, true);\n",
    "        sendinitclient(*cl);\n        if(clientrole != CR_DEFAULT) changeclientrole(sender, clientrole, NULL, true);\n        cfwelcome(sender);\n")
rep("    if(!sg->sispaused) sg->gamemillis += diff;\n    servmillis = nextmillis;\n",
    "    if(!sg->sispaused) sg->gamemillis += diff;\n    servmillis = nextmillis;\n    cfwelcome_tick();\n")
open(p, "w", encoding="latin-1").write(s)

# Versão oficial: sem isto o código compila como "versão de desenvolvimento", que fala com o masterserver
# na porta 28758 e com a versão -1302. O masterserver não atende nessa porta ("could not connect").
# Com PRODUCTION fica igual ao servidor oficial: porta 28760 e versão 1302.
h = os.path.join(src, "cube.h")
c = open(h, encoding="latin-1").read()
if "\n#define PRODUCTION\n" not in c:
    if c.count("//#define PRODUCTION\n") != 1:
        sys.exit("não achei //#define PRODUCTION no cube.h")
    c = c.replace("//#define PRODUCTION\n", "#define PRODUCTION\n")
    open(h, "w", encoding="latin-1").write(c)
print("ok")
