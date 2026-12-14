"""Gera db/013_bestiario.sql: os inimigos dos documentos do projeto como NPCs prontos.
Atributos: FOR DES CON INT SAB CAR. Iniciativa = DES/2 + nível (para baixo).
Ataques com teste (sem rolagem de acerto) ficam com acerto 0 e o teste no nome."""
import json

def a(nome, acerto, dano):
    return {"nome": nome, "acerto": acerto, "dano": dano}

B = [
 # ---------------- A Estufa ----------------
 dict(nome="Rose Hydra", tipo="chefe", nivel=12, hp=260, res=28, at=(18,8,12,6,14,16), fonte="A Estufa",
  ataques=[a("Mordida de Espinhos (+1d8 necrótico, 6 m)",18,"2d10"),
           a("Sopro de Esporos (cone 12 m, CON CD 20, metade no sucesso)",0,"6d10"),
           a("Podar (área 3 m, concussivo)",0,"4d8")],
  hab="""PV 260 é o tronco. CABEÇAS: cada uma é um alvo à parte com 45 PV e Resistência 24; o dano nelas não reduz o tronco.
Rebroto: cabeça a 0 PV brota 2 novas de 25 PV no próximo turno dela (máximo pelos Bulbos-Mãe: 0→8 cabeças, 1→6, 2→4 e rebrota só 1, 3→não rebrota, começa com 4).
Cauterizar: fogo ou 1 dose de Sal no toco na mesma rodada impede o rebroto.
Couraça de Raiz: com qualquer cabeça viva, o tronco sofre metade do dano.
Salva de Botões (Ação Grande): 1 Mordida por cabeça viva, máximo 4.
Sopro de Esporos: recarrega 5–6; quem falhar ganha +1 Esporo.
Perfume (Ação Bônus): alvo a 18 m, SAB CD 24 ou gasta o movimento se aproximando e não a ataca.
Ações da Roseira (3/rodada): Chamado (1) acorda um Deadrose · Raízes (1) FOR CD 20 ou Agarrado · Podar (2).
Andar da Roseira (Alerta 8): desloc. 12 m, perde a Couraça, +2 cabeças.""",
  notas="Resiste: perfurante, necrótico, veneno · Imune: charme, pavor, veneno · Vulnerável: fogo, sal (sal = dano máximo).\nSanidade: olhar o miolo de um botão −5.\nPrioriza derrubar a 0 PV, não matar: caído vira muda e as raízes o puxam para um nicho."),
 dict(nome="Deadrose Hunter", tipo="monstro", nivel=9, hp=70, res=22, at=(10,16,8,8,14,6), fonte="A Estufa",
  ataques=[a("Dardo de Espinho (+1d6 veneno, 24 m)",16,"2d8")],
  hab="""Plantado: imóvel no micélio, só SAB CD 22 o encontra antes do primeiro tiro.
Dardo de Espinho (Ação Grande): 2 ataques.
Marca de Pólen (Ação Bônus): alvo atingido; todo Deadrose tem vantagem contra ele e a Hydra sabe onde está (até lavar em água corrente ou usar sal).
Colheita: se derruba alguém a 0 PV, para de atirar e vai buscar o corpo.
Ao morrer: nuvem de 3 m, +1 Esporo (queime ou salgue o corpo).""",
  notas="Imune: charme, pavor, veneno · Vulnerável: fogo, sal."),
 dict(nome="Deadrose Knight", tipo="monstro", nivel=10, hp=130, res=27, at=(15,8,12,6,10,8), fonte="A Estufa",
  ataques=[a("Malho de Raiz (concussivo, 3 m)",15,"3d8")],
  hab="""Escudo de Micélio: −8 de dano em todo ataque pela frente (não vale pelas costas/flanco).
Malho de Raiz (Ação Grande): 2 ataques; no acerto, FOR CD 22 ou é empurrado 3 m.
Vigília (Ação Bônus): uma criatura não passa por ele sem sofrer ataque de oportunidade, mesmo com Desengajar.
Ao morrer: explode em esporo, +1 Esporo para todos a 3 m.""",
  notas="Imune: charme, pavor, veneno, Caído · Vulnerável: fogo, sal."),
 dict(nome="Deadrose Duel", tipo="monstro", nivel=10, hp=90, res=24, at=(12,18,9,10,12,14), fonte="A Estufa",
  ataques=[a("Estoque de Espinho (+1d6 necrótico, 3 m)",18,"2d8")],
  hab="""Estoque de Espinho (Ação Grande): 2 ataques.
Etiqueta do Espinho: no início aponta uma criatura e só luta com ela. Se outro atacar, curar o apontado ou interferir: +1 ataque por turno (permanente), dano dobrado contra quem interferiu, e passa a apontar para essa pessoa.
Aparar (Reação): corpo a corpo que o acerta tem o dano reduzido em 2d10; se zerar, ataque livre.
Passo de Pétala (Ação Bônus): 9 m sem ataque de oportunidade (não abaixo da metade dos PV).""",
  notas="Imune: charme, pavor, veneno · Vulnerável: fogo, sal.\nAo morrer: saúda com a lâmina e cai."),
 dict(nome="Bulbo-Mãe", tipo="monstro", nivel=1, hp=60, res=10, at=(1,1,1,1,1,1), fonte="A Estufa", ini=0,
  ataques=[],
  hab="""Reservatório da Rose Hydra (há 3 na caverna). Imune a perfurante.
Estourar (cortante/concussivo): inunda a câmara (+1 Esporo para todos) e rebrota em uma semana.
Queimar ou salgar: mata de verdade.
Em ambos os casos: +2 Alerta e a Hydra grita de luto. Cada Bulbo destruído enfraquece a Hydra.""",
  notas="Não age em combate."),
 # ---------------- O Sangraal ----------------
 dict(nome="Elias Vorne, o Sujo (Alquimista)", tipo="chefe", nivel=13, hp=340, res=28, at=(18,10,12,16,12,8), fonte="O Sangraal - O Alquimista",
  ataques=[a("Tentáculo (+1d8 Sangue, 4,5 m; FOR CD 26 ou Agarrado)",18,"2d10"),
           a("Mordida em Agarrado (+2d8 Sangue, cura o dano de Sangue)",18,"3d8"),
           a("Frasco: Fogo líquido (esfera 3 m, DES CD 24)",0,"5d8"),
           a("Frasco: Coagulante (esfera 3 m, DES CD 24, Sangrando 1d8/turno)",0,"4d8"),
           a("Chuva de Sangue (Fase 2, DES CD 24, cura metade)",0,"8d8")],
  hab="""Veias: recupera 15 PV por caçador ligado no início do turno (4 caçadores; cada um perde 1d10).
Ataque Múltiplo (Ação Grande): 2 Tentáculos + 1 Mordida, ou 2 Frascos. Gás de Pálido: CON CD 24 ou Envenenado e cego ao sol 1 min.
Ele Conhece as Poções (Reação): piora o efeito colateral de poção bebida a 9 m.
Frasco do "NÃO": se vê o frasco, para 1 rodada e oferece soltar os caçadores em troca.
Abrir um Tanque (Ação Bônus, fim das rodadas pares): entra uma Cópia de Morana.
Puxar pela Veia (Reação): puxa o caçador 3 m quando o tubo é cortado.
FASE 2 (170 PV): bebe o tanque 7; Tentáculo 6 m e agarra 3; perde resistência a Sangue; ganha Chuva de Sangue (recarrega 5–6); fala com a voz da Morana.""",
  notas="CD Alquímica 24 · CD de Força 26.\nResiste: necrótico, Sangue, veneno · Imune: Pavor, doença · Vulnerável: Luz, sal (dano máximo).\nSanidade: ver o rosto da Morana na carne dele −5."),
 dict(nome="Cópia de Morana", tipo="monstro", nivel=9, hp=60, res=21, at=(10,16,6,4,8,14), fonte="O Sangraal - O Alquimista",
  ataques=[a("Garras (+1d6 Sangue)",16,"2d6")],
  hab="""Garras (Ação Grande): 2 ataques.
Grito do Corvo (Ação Grande, 1×): criaturas a 9 m, SAB CD 20 ou −5 Sanidade e Apavoradas até o fim do próximo turno.
Sujo: na primeira vez que vê o Alquimista, diz "sujo" e ele perde Reação e Ação Bônus no próximo turno.
Memória Quebrada: ouvir o nome Alethia faz ela parar de lutar e chorar.
De tanque quebrado: começa com metade dos PV.""",
  notas="Imune: Pavor · Vulnerável: Luz, sal.\nSanidade: reconhecer a Morana nela −5 (só a primeira vez)."),
 dict(nome="Caçador Liberto", tipo="npc", nivel=6, hp=25, res=18, at=(12,12,10,10,14,10), fonte="O Sangraal - O Alquimista",
  ataques=[a("Golpe (+2d8 Luz com símbolo da Igreja)",12,"1d8")],
  hab="""Aliado do grupo depois de solto (age no fim da rodada).
Fraco: sem arma, pode pegar uma do chão. Desloc. 6 m.
Por turno, escolha: Golpe · Prece (aliado a 9 m com vantagem no próximo teste de defesa) · Apontar o Tanque (diz qual é o 7 ou qual tubo é de quem).""",
  notas="PV 25 no máximo (o que sobrou). Os símbolos da Igreja chamam as Armaduras dos Caçadores."),
 dict(nome="Armadura dos Caçadores", tipo="monstro", nivel=11, hp=140, res=29, at=(16,6,14,3,14,4), fonte="O Sangraal - Armadura dos Caçadores",
  ataques=[a("Armadura Rush (linha 18 m, DES CD 23, Caído; metade no sucesso)",0,"10d12+35"),
           a("Golpe Cego (2 ataques; FOR CD 23 ou empurrado 3 m)",16,"2d12"),
           a("Colisão (nela mesma, Atordoada)",0,"3d12")],
  hab="""Cega: só percebe som a 30 m. Furtividade contra CD 21, só quando o personagem faz algo que soa.
Silêncio: nada · Ruído: a viseira vira; 2º Ruído no mesmo lugar = Rush · Estrondo: Rush imediato (reação).
O Som da Fé: símbolos da Igreja soam sempre (Ruído mesmo parado).
Eco no Aço: dano Sonoro dobrado e Atordoada até o fim do próximo turno, mas toda magia Sonora é Estrondo para as outras.
Rush (1×/rodada): quem fez o barulho testa com desvantagem. Bater em parede/outra Armadura antes dos 18 m = Colisão.
Ressonância: depois de um Rush fica Surda, sem Rush e com ataques contra ela em vantagem até o fim do próximo turno.""",
  notas="Resiste: cortante, perfurante · Imune: Cegueira, charme, Pavor, veneno, ilusões visuais · Vulnerável: Sonoro.\nSanidade: ver os olhos se mexendo na viseira −5.\nAo chegar a 0 PV: o caçador dentro sussurra uma frase (−5 Sanidade) e morre."),
 # ---------------- Hino Abissal ----------------
 dict(nome="Vashkael, o Lapidário", tipo="chefe", nivel=13, hp=280, res=28, at=(10,16,12,18,14,16), fonte="Capítulo Final - Hino Abissal",
  ataques=[a("Cinzel de Âmbar (+2d6 Trevas, 3 m; Fase 2 +1d8 Trevas)",16,"2d8"),
           a("Lapidar (9 m, CAR CD 24; falha: −1 grão e Cega)",0,"6d8"),
           a("Raio dos Dedos (linha 18 m, DES CD 24)",0,"5d10")],
  hab="""Coroa Invertida: comanda os Lapidados. Alvo à parte (Resistência 28, 60 PV, desvantagem enquanto erguida); quebrar liberta todos.
Leitor por cima do ombro: o primeiro ataque de cada personagem contra ele tem desvantagem.
Aversão à Repetição: desvantagem contra Carrossel e Canção de Ninar; 2d8 sonoro quando alguém a 9 m usa Sustentar a Canção.
Cinzel (Ação Grande): 2 ataques. Lapidar recarrega 5–6.
Abrir o Olho (Ação Grande): Relógio +1 (+1 a cada 2 Lapidados sob a lente, até +3); 25+ de dano no intervalo cancela.
Passo Fora de Ordem (Ação Bônus): teleporta para onde já esteve no combate.
Escudo de Olhos (Reação): um Lapidado a 3 m recebe o golpe.
Ações do Arauto (2/rodada): Ordenar (1) · Cinzel (1) · Estilhaçar o Instante (2): SAB CD 24 ou sem Reação e Ação Bônus.
FASE 2 (140 PV): Lapidados testam CAR CD 20 para se libertar; Abrir o Olho +1 extra.""",
  notas="Resiste: Trevas · Imune: Pavor, charme.\nSanidade: olhar a Coroa de perto −5.\nFora do Abismo foge à metade dos PV."),
 dict(nome="Lapidado", tipo="monstro", nivel=9, hp=60, res=22, at=(10,14,8,8,12,10), fonte="Capítulo Final - Hino Abissal",
  ataques=[a("Areia Afiada (+1d6 Trevas, 3 m)",14,"2d6")],
  hab="""A lente: alvo à parte (Resistência 24, 20 PV); quebrar liberta o Dakar (Incapacitado 1 rodada).
Chamar pelo nome (Lista de Sahar): Ação Grande + CAR CD 20 também liberta.
Marionete: só ataca quem atacou ele ou Vashkael; senão fica de joelhos alimentando a Coroa.
Areia Afiada (Ação Grande): 2 ataques.
Visão Roubada (Reação): ataque contra Vashkael a 9 m tem desvantagem.
Liberto: não luta; o Relógio desce 1 por rodada (até −2 no total).""",
  notas="Use 4 no Encontro. Imune: charme, Pavor.\nAo morrer: quem deu o golpe perde 5 de Sanidade."),
 dict(nome="Sonho Solto", tipo="monstro", nivel=8, hp=30, res=20, at=(6,14,6,4,12,12), fonte="Capítulo Final - Hino Abissal",
  ataques=[a("Toque da Maré (psíquico; SAB CD 18 ou −5 Sanidade)",14,"2d6")],
  hab="""Maré: 1d4 surgem a cada rodada no Leito (máximo 6 em cena).
Rosto emprestado: o personagem cuja memória ele tem pode absorvê-lo com Ação Bônus e recupera 1 grão.""",
  notas="Flutua 9 m. Resiste: cortante, perfurante, contusão · Vulnerável: sonoro, Luz · Imune: Pavor, charme, Inconsciente."),
 # ---------------- O Palácio das Fadas ----------------
 dict(nome="Lion El Johnson, Primarca I", tipo="chefe", nivel=20, hp=600, res=40, at=(22,16,20,16,18,20), fonte="O Palácio das Fadas",
  ataques=[a("Lâmina do Primeiro Juramento (+2d8 Luz; ignora Barreira)",22,"4d10"),
           a("Lanterna do Juízo (Luz, 36 m)",16,"3d10"),
           a("Investida do Leão (linha 24 m, DES CD 34, Caída)",0,"8d10")],
  hab="""Vontade do Primarca (3×/dia): passa num teste de defesa que falhou.
O Velho Leão (Fase 1): sem Rugido e só 2 ataques de Lâmina.
Caçador de Truques: ilusão atingida se desfaz; ataque de oportunidade em Yarix que aparece a 3 m.
Ferro Frio: feéricos atingidos não se teleportam até o próximo turno.
O Peso do Juramento: tocar no motivo da aposentadoria (CAR CD 26) faz ele perder o turno (1×/combate).
Ataque Múltiplo: 3 Lâminas (2 na Fase 1) ou 2 Lanternas. Investida recarrega 5–6.
Rugido do Primarca (Fase 2, 1×): inimigos a 18 m SAB CD 32 ou Apavorados e −10 Sanidade; aliados imperiais +30 PV.
Muralha do Império (Reação): ataque em desvantagem ou área pela metade para ele e um aliado a 3 m.
Ações do Primarca (3/rodada): Golpe (1) · Avançar (1) · Ordem de Comando (2) · Desfazer o Truque (2).
FASE 2 (300 PV): 3 ataques, +2d8 Luz na Lâmina, Rugido liberado.""",
  notas="CD de Força 34 · CD de Carisma 32 · Defesas: FOR +22, CON +20, SAB +18.\nResiste: cortante/perfurante/contusão não mágicos, Trevas · Imune: Pavor, Enraizado.\nSanidade: vê-lo de perto na Fase 2 −5."),
 dict(nome="Yarix, Senhor das Fadas", tipo="chefe", nivel=20, hp=450, res=34, bar=30, at=(8,20,14,18,18,22), fonte="O Palácio das Fadas",
  ataques=[a("Toque de Espinho (+2d10 Trevas; CON CD 34 ou Enraizado)",20,"3d10"),
           a("Lâmina de Luar (cada uma; DES CD 34, +1d10 cortante)",0,"3d10"),
           a("Tempestade de Pétalas (esfera 9 m, DES CD 34)",0,"8d10")],
  hab="""Barreira de Orvalho: repõe 30 de Barreira no início de cada turno.
Senhor da Casa: não pode ser surpreendido no Palácio.
Mil Reflexos: 3 reflexos; ao ser atingido role 1d4, em 1–3 um reflexo cai no lugar. Recria 1 por turno.
Toda Promessa Tem Preço: lembrar uma promessa dele (CAR CD 26) faz ele perder o turno (1×/combate).
Promessa da Coroa (3×/dia): passa num teste de defesa que falhou.
Ataque Múltiplo: 3 Lâminas de Luar ou 2 Toques de Espinho.
Glamour Real (recarrega 5–6): SAB CD 34 ou Enfeitiçado e ataca o aliado; −5 Sanidade sempre.
Abrir sob os Pés: DES CD 34 ou é teleportado pelo Palácio (ou some 1d4 rodadas com Portal Livre).
Passo entre Portais (Ação Bônus) · Estilhaço de Céu (Reação): o ataque erra e ele reaparece a 9 m.
Ações de Corte (3/rodada): Lâmina (1) · Dança (1) · Sussurro (2) · Espinhal (2).
FASE 2 (225 PV): Espelho atacável, +2d10 Luz nas Lâminas, Abrir sob os Pés em 2 criaturas.""",
  notas="Voo 18 m. CD Mágica 34 (Mente/Luz/Trevas), 30 (utilitárias e elementais). Defesas: CAR +22, DES +20, SAB +18.\nResiste: Luz, Trevas, sonoro · Imune: charme, Pavor, Enraizado · Vulnerável: Ferro Frio.\nSanidade: ver a forma verdadeira −10.\nA 0 PV vira pétalas e renasce em um ano e um dia."),
 dict(nome="Legionário do Império", tipo="monstro", nivel=12, hp=140, res=30, at=(16,12,14,10,10,10), fonte="O Palácio das Fadas",
  ataques=[a("Espada (cortante)",16,"2d10")],
  hab="2 ataques. Carrega 1 Âncora de Ferro Frio; com Ordem de Comando, crava como Reação.",
  notas="Ficha resumida do documento (atributos estimados)."),
 dict(nome="Fada da Corte", tipo="monstro", nivel=12, hp=90, res=28, at=(6,16,10,12,12,16), fonte="O Palácio das Fadas",
  ataques=[a("Luz das Fadas (18 m, DES CD 26)",0,"4d8")],
  hab="Voo 12 m. Arranca Âncora com +14 e sofre o Ferro Frio.",
  notas="Ficha resumida do documento (atributos estimados)."),
]

def sql_str(s):
    return "'" + s.replace("'", "''") + "'"

linhas = ["-- Gênesis: Ascension — 013_bestiario.sql",
          "-- Inimigos dos documentos do projeto como NPCs prontos (gerado por tools/bestiario.py).",
          "-- Não duplica: só insere quem ainda não existe com o mesmo nome.", ""]
for b in B:
    FOR, DES, CON, INT, SAB, CAR = b["at"]
    dados = {
        "hp": b["hp"], "barreira": b.get("bar", 0), "resistencia": b["res"],
        "iniciativa": b.get("ini", DES // 2 + b["nivel"]),
        "atributos": {"FOR": FOR, "DES": DES, "CON": CON, "INT": INT, "SAB": SAB, "CAR": CAR},
        "ataques": b["ataques"],
        "habilidades": b["hab"].strip(),
        "anotacoes": (b["notas"].strip() + "\nFonte: " + b["fonte"] + ".").strip(),
    }
    linhas.append(
        f"INSERT INTO npcs (nome, tipo, nivel, dados) SELECT {sql_str(b['nome'])}, '{b['tipo']}', {b['nivel']}, "
        f"{sql_str(json.dumps(dados, ensure_ascii=False))}::jsonb "
        f"WHERE NOT EXISTS (SELECT 1 FROM npcs WHERE nome = {sql_str(b['nome'])});")
open("db/013_bestiario.sql", "w").write("\n".join(linhas) + "\n")
json.dump([l[:-1] for l in linhas if l.startswith("INSERT")], open("/tmp/best.json", "w"), ensure_ascii=False)
print(len(B))
