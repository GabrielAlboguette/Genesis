"""Extrai skills do markdown do Homebrewery para skills.json (site Gênesis)."""
import re, json, sys, unicodedata

linhas = open(sys.argv[1], encoding='utf-8').read().split('\n')
saida = sys.argv[2]

def slug(s):
    s = unicodedata.normalize('NFKD', s).encode('ascii', 'ignore').decode().lower()
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')

def limpar(s):
    s = re.sub(r'!\[[^\]]*\]\([^)]*\)(\{[^}]*\})?', '', s)
    s = re.sub(r'<br\s*/?>', ' ', s)
    s = re.sub(r'\*\*|__', '', s)
    s = re.sub(r'(?<!\w)\*(?!\s)|(?<!\s)\*(?!\w)', '', s)
    s = s.replace('\\column', '').replace('\\page', '')
    return re.sub(r'[ \t]+', ' ', s).strip()

def ignorar_linha(l):
    t = l.strip()
    return (not t or t in (':', '---', '___', '}}') or t.startswith('{{') or t.startswith('#####')
            or t.startswith('\\page') or t.startswith('\\column') or t.startswith('![') or t.startswith('|'))

ATR = {'FOR': 'FOR', 'FORÇA': 'FOR', 'DES': 'DES', 'DESTREZA': 'DES', 'INT': 'INT', 'INTELIGÊNCIA': 'INT',
       'SAB': 'SAB', 'SABEDORIA': 'SAB', 'CAR': 'CAR', 'CARISMA': 'CAR', 'CON': 'CON', 'CONSTITUIÇÃO': 'CON'}
RE_DADO = re.compile(r'(?<![\w])(\d+)\s*[dD](\d+)(?:\s*\+\s*(FOR|DES|INT|SAB|CAR|CON|Força|Destreza|Inteligência|Sabedoria|Carisma|Constituição)\b)?')
RE_PD = re.compile(r'(\d+)\s*x?\s*\.?\s*P\.\s*D\.?', re.I)
RE_CD = re.compile(r'CD\s*=\s*Profici[êe]ncia\s*\+\s*(Força|Destreza|Inteligência|Sabedoria|Carisma|Constituição|FOR|DES|INT|SAB|CAR|CON)', re.I)

def enriquecer(item):
    texto = item['nome'] + ' ' + (item.get('tags') or '') + ' ' + item['descricao']
    dados, vistos = [], set()
    for m in RE_DADO.finditer(texto):
        qtd, lados = int(m.group(1)), int(m.group(2))
        if lados not in (2, 4, 6, 8, 10, 12, 20, 100) or not 1 <= qtd <= 20:
            continue
        atr = ATR.get((m.group(3) or '').upper())
        chave = (qtd, lados, atr)
        if chave in vistos:
            continue
        vistos.add(chave)
        dados.append({'qtd': qtd, 'lados': lados, 'atributo': atr})
    item['dados'] = dados
    pd = RE_PD.search(texto)
    item['pd'] = int(pd.group(1)) if pd else None
    cd = RE_CD.search(texto)
    item['cd'] = ATR.get(cd.group(1).upper()) if cd else None
    return item

skills = []
def add(tipo, origem, nome, descricao, sub=None, nivel=None, categoria=None, extra=None):
    nome = limpar(nome).strip(' :—–-')
    tags = None
    mt = re.search(r'\s*\(([^()]*)\)\s*$', nome)
    if mt and len(nome) > len(mt.group(0)) + 2:
        tags, nome = mt.group(1).strip(), nome[:mt.start()].strip(' :—–-')
    descricao = '\n'.join(x for x in (limpar(d) for d in descricao) if x).strip()
    descricao = re.sub(r'(?m)^\s*(-{3,}|:{2,})\s*$\n?', '', descricao).strip()
    # "**Criados por SIRA, a IA Suprema**, os APEX são..." é uma frase de apresentação, não uma habilidade:
    # vira "Origem" com a frase inteira (antes o texto começava com vírgula).
    if descricao.startswith(','):
        descricao = nome + descricao
        nome = 'Origem'
    if not nome or nome in ('Traços', 'Traços Adicionais', 'Cultura') or nome.lower().startswith('obs'):
        return
    if tipo == 'classe' and re.match(r'^(Feat( Inicial)?|Skill d[ae] Subclasse|Habilidade da Subclasse|Escolha (uma|sua) Subclasse)$', nome):
        return
    if not descricao and tipo in ('raca', 'subraca', 'feat'):
        return
    item = {'id': slug('-'.join(str(x) for x in (tipo, origem, sub or '', nivel or '', nome) if x != '')),
            'tipo': tipo, 'origem': origem, 'sub': sub, 'nivel': nivel, 'categoria': categoria,
            'nome': nome, 'descricao': descricao, 'tags': tags}
    if extra:
        item.update(extra)
    base, n = item['id'], 2
    while any(s['id'] == item['id'] for s in skills):
        item['id'] = f'{base}-{n}'; n += 1
    skills.append(enriquecer(item))

def h1(nome, depois=0):
    """Linha (1-based) do título '# nome' — assim o script não depende de números de linha fixos."""
    alvo = re.compile(r'^#\s+' + re.escape(nome) + r'\s*$')
    for i in range(depois, len(linhas)):
        if alvo.match(linhas[i]):
            return i + 1
    raise SystemExit(f'Título "# {nome}" não encontrado no livro')

def proximo_h1(linha):
    for i in range(linha, len(linhas)):
        if re.match(r'^#\s+\S', linhas[i]):
            return i + 1
    return len(linhas) + 1

def nivel_titulo(h):
    return len(h) - len(h.lstrip('#'))

# ---------------------------------------------------------------- CLASSES
CLASSES = [(n, h1(n)) for n in ('Ladino', 'Bardo', 'Guardião', 'Selvagem', 'Caçador', 'Feiticeiro', 'Necromante')]
FIM_CLASSES = h1('Lista de Feitiços')
RE_NIVEL = re.compile(r'^\s*-?\s*\*\*\s*N[íi]vel\s+(\d+)\s*(?:[–:-]\s*)?(.*?)\*\*\s*(.*)$')

def bloco_classe(nome, ini, fim):
    sub, modo, atual = None, 'prog', None
    def fecha():
        nonlocal atual
        if atual:
            add(atual['tipo'], nome, atual['nome'], atual['desc'], sub=atual['sub'], nivel=atual['nivel'])
        atual = None
    for l in linhas[ini:fim]:
        t = l.strip()
        if t.startswith('#') and not t.startswith('#####'):
            h = nivel_titulo(t); titulo = limpar(t.lstrip('#'))
            if h == 1 and limpar(titulo) != nome:
                fecha(); modo = 'fora'; continue
            if h == 2:
                fecha()
                if titulo.lower().startswith('subclasse'):
                    modo = 'sub'; sub = None
                elif 'Progress' in titulo:
                    modo = 'prog'
                else:
                    modo = 'fora' if modo == 'sub' or 'Notável' in titulo or 'Servos' in titulo else modo
                continue
            if h == 3:
                fecha()
                if 'Progress' in titulo:
                    modo = 'prog'
                elif modo == 'sub':
                    sub = titulo.strip()
                elif 'Tabela' in titulo or 'Notável' in titulo:
                    modo = 'fora'
                continue
        if modo == 'fora':
            continue
        m = RE_NIVEL.match(l)
        if m and (modo == 'prog' or (modo == 'sub' and sub)):
            fecha()
            n, titulo, resto = int(m.group(1)), m.group(2).strip(), m.group(3)
            # formato "- **Nível 3:** *Nome* — descrição"
            if not titulo:
                mm = re.match(r'\s*\*([^*]+)\*\s*[—–-]?\s*(.*)', resto)
                titulo, resto = (mm.group(1), mm.group(2)) if mm else (resto.split('—')[0], '—'.join(resto.split('—')[1:]))
            atual = {'tipo': 'subclasse' if modo == 'sub' else 'classe', 'nome': titulo, 'nivel': n,
                     'sub': sub if modo == 'sub' else None, 'desc': [resto] if resto.strip() else []}
            continue
        if atual and not ignorar_linha(l):
            atual['desc'].append(l.strip())
    fecha()

for i, (nome, ini) in enumerate(CLASSES):
    fim = CLASSES[i + 1][1] if i + 1 < len(CLASSES) else FIM_CLASSES
    bloco_classe(nome, ini - 1, fim - 1)

# ---------------------------------------------------------------- FEATS
RE_BOLD = re.compile(r'^\s*-?\s*\*\*(.+?)\*\*\s*[:：]?\s*(.*)$')
cat, atual = None, None
def fecha_feat():
    global atual
    if atual:
        add('feat', 'Feats', atual['nome'], atual['desc'], categoria=atual['cat'])
    atual = None
for l in linhas[h1('Feats') - 1:h1('Híbridos') - 1]:
    t = l.strip()
    if t.startswith('###') and not t.startswith('#####'):
        fecha_feat(); cat = limpar(t.lstrip('#')); continue
    if not cat:
        continue
    m = RE_BOLD.match(l)
    if m and t.startswith(('-', '**')) and len(m.group(1)) < 60:
        fecha_feat(); atual = {'nome': m.group(1), 'desc': [m.group(2)] if m.group(2) else [], 'cat': cat}; continue
    if atual and not ignorar_linha(l):
        atual['desc'].append(t)
fecha_feat()

# ---------------------------------------------------------------- RAÇAS
# (nome no catálogo, título do capítulo no livro)
RACAS = [(n, h1(t)) for n, t in (('Híbrido', 'Híbridos'), ('Dakar', 'Dakar'), ('Vampiro', 'Vampiros'),
         ('Revenant', 'Revenants'), ('Fada', 'Fadas'), ('Humano', 'Humanos'), ('Anjo', 'Anjos'),
         ('Thal’vorae', 'Thal’vorae'), ('Anão', 'Anões'), ('Draconiano', 'Draconianos'), ('Elfo', 'Elfos'),
         ('Yokai', 'Yokai'), ('Alvorion', 'Alvorions'), ('Echo', 'Echos'))]
FIM_RACAS = h1('Ladino')
ZONA_TRACO = ('traço', 'habilidades inatas', 'fisiologia', 'essência', 'magia natural', 'asas frágeis',
              'leveza', 'existência', 'amuleto')
FORA = ('sociedade', 'cultura', 'nomes', 'notáv', 'equipamento', 'itens', 'lore', 'curiosidade', 'relíquia',
        'artefato', 'inimigo', 'conflito', 'panteão', 'torneio', 'origem', 'adapta', 'combate', 'runa',
        'hierarquia', 'chamado', 'sinais', 'efeitos no', 'tabela de discent', 'tabela de vulner', 'evolução',
        'tradições', 'rituais', 'covens', 'corvos', 'venatores', 'igreja', 'zeladores', 'errantes',
        'remanescentes', 'refúgios', 'caminho da prata', 'filhos de', 'quando a natureza', 'quatro tradi',
        'dons ancestrais', 'magia e hibridismo', 'estilo de', 'para ', 'princip', 'detalhes de')

def parse_tabela_magia(nome_raca, idx, categoria):
    """Tabela | Feitiço | Custo | Efeito | CD |"""
    j = idx
    while j < len(linhas) and not linhas[j].strip().startswith('|'):
        j += 1
    cab = [limpar(c).lower() for c in linhas[j].strip().strip('|').split('|')]
    j += 2
    while j < len(linhas) and linhas[j].strip().startswith('|'):
        cols = [limpar(c) for c in linhas[j].strip().strip('|').split('|')]
        d = dict(zip(cab, cols))
        nome = cols[0]
        partes = [f'{k.capitalize()}: {v}' for k, v in d.items() if k not in ('feitiço', 'nome') and v and v != 'N/A']
        add('raca', nome_raca, nome, partes, categoria=categoria)
        j += 1

for i, (nome, ini) in enumerate(RACAS):
    fim = RACAS[i + 1][1] if i + 1 < len(RACAS) else FIM_RACAS
    sub, zona, em_sub, atual, h3 = None, False, False, None, None
    def fecha_r():
        global atual
        if atual:
            add('subraca' if atual['sub'] else 'raca', nome, atual['nome'], atual['desc'], sub=atual['sub'])
        atual = None
    for k in range(ini - 1, fim - 1):
        l = linhas[k]; t = l.strip()
        if t.startswith('#') and not t.startswith('#####'):
            fecha_r()
            h = nivel_titulo(t); titulo = limpar(t.lstrip('#')); tl = titulo.lower()
            if 'tabela de feitiços' in tl:
                cat = next((limpar(linhas[x].lstrip('#')) for x in range(k, ini - 2, -1)
                            if linhas[x].startswith('## ')), 'Magia racial')
                parse_tabela_magia(nome, k, cat.split(':')[0])
                zona = False; continue
            if h <= 2:
                em_sub = 'sub-ra' in tl
                zona = em_sub
                sub = None
                if h == 1 and k > ini - 1 + 2:
                    zona = em_sub = False
                continue
            if h == 3:
                if em_sub and 'detalhes' in tl:
                    zona = True  # elfos: os traços ficam em "X em Detalhes"
                elif em_sub:
                    sub = re.sub(r'^(os|as)\s+', '', titulo.split('(')[0].strip(), flags=re.I).strip()
                    zona = True
                elif any(x in tl for x in ZONA_TRACO):
                    zona = True; sub = None
                    if 'traço' not in tl:
                        atual = {'nome': titulo, 'desc': [], 'sub': None}
                else:
                    zona = False
                continue
        if not zona:
            continue
        m = RE_BOLD.match(l)
        if m and len(m.group(1)) < 70 and 'Traços Adicionais' not in m.group(1):
            if atual and atual['nome'] and not atual['desc'] and t.startswith('**') is False:
                pass
            fecha_r(); atual = {'nome': m.group(1), 'desc': [m.group(2)] if m.group(2) else [], 'sub': sub}; continue
        if atual and not ignorar_linha(l):
            atual['desc'].append(t)
    fecha_r()

# ---------------------------------------------------------------- MAGIAS (tabelas do grimório)
nivel_magia = None
_ini_magias = h1('Lista de Feitiços')
for k in range(_ini_magias - 1, proximo_h1(_ini_magias) - 1):
    t = linhas[k].strip()
    if 'Lista de Truques' in t: nivel_magia = 0
    mm = re.search(r'Magias de (\d)º Nível', t)
    if mm: nivel_magia = int(mm.group(1))
    linha_tabela = t.startswith('| **') or (nivel_magia == 0 and re.match(r'^\|\s*\d+\s*\|', t))
    if linha_tabela and nivel_magia is not None and not t.startswith('| **#') and not t.startswith('| **Nome'):
        cols = [limpar(c) for c in t.strip('|').split('|')]
        if nivel_magia == 0:
            _, nome, atr, efeito, dano, evol = (cols + [''] * 6)[:6]
            desc = [efeito] + ([f'Dano/Teste: {dano}'] if dano and dano != '—' else []) + ([f'Evolução (nv 10): {evol}'] if evol else [])
            add('magia', 'Grimório', nome, desc, nivel=0, categoria='Truques', extra={'atributo': atr})
        else:
            nome, atr, efeito, dano = (cols + [''] * 4)[:4]
            desc = [efeito] + ([f'Dano/Teste: {dano}'] if dano and dano != '—' else [])
            add('magia', 'Grimório', nome, desc, nivel=nivel_magia, categoria=f'{nivel_magia}º nível', extra={'atributo': atr})

# ---------------------------------------------------------------- DONS CROMÁTICOS
for k in range(h1('Dons Cromáticos') - 1, h1('Tabela Cromática') - 1):
    t = linhas[k].strip()
    if t.startswith('| **') and 'Cor' not in t[:10]:
        cols = [limpar(c) for c in t.strip('|').split('|')]
        if len(cols) >= 4:
            add('cor', cols[0], 'Dom Cromático', [cols[3]], categoria='Dom Cromático')

# ---------------------------------------------------------------- MARCOS DE PROGRESSÃO
# Em que nível de cada classe se escolhe um feat e a subclasse (usado no "Subir de nível")
progressao = {}
for i, (nome, ini) in enumerate(CLASSES):
    fim = CLASSES[i + 1][1] if i + 1 < len(CLASSES) else FIM_CLASSES
    marcos = {'feats': [], 'subclasse': None}
    for l in linhas[ini - 1:fim - 1]:
        m = RE_NIVEL.match(l)
        if not m:
            continue
        n, titulo = int(m.group(1)), limpar(m.group(2))
        if re.match(r'^Feat', titulo) and n not in marcos['feats']:
            marcos['feats'].append(n)
        elif re.match(r'^Escolha (uma|sua) Subclasse', titulo) and marcos['subclasse'] is None:
            marcos['subclasse'] = n
    progressao[nome] = marcos
import os
json.dump(progressao, open(os.path.join(os.path.dirname(saida), 'progressao.json'), 'w', encoding='utf-8'),
          ensure_ascii=False, indent=1)

for x in skills:
    for k in [k for k, v in x.items() if v is None or v == []]:
        del x[k]
json.dump(skills, open(saida, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
from collections import Counter
print(len(skills), Counter((s['tipo']) for s in skills))
print(Counter((s['tipo'], s['origem']) for s in skills))
