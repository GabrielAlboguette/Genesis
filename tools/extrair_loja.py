"""
Extrai os itens à venda (capítulos da loja, itens raros, anéis e minérios) para loja.json.

Uso:  python3 tools/extrair_loja.py <fonte.md> src/Genesis.Web/wwwroot/data/loja.json
Pega toda tabela markdown, a partir de "# Equipamentos Iniciais", que tenha preço:
numa coluna "Preço"/"Valor" ou no título #### logo acima (ex.: "Anéis ... · 350 ₭").
"""
import json, re, sys, unicodedata

linhas = open(sys.argv[1], encoding='utf-8').read().split('\n')
saida = sys.argv[2]


def slug(s):
    s = unicodedata.normalize('NFKD', s).encode('ascii', 'ignore').decode().lower()
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')


def limpar(s):
    s = re.sub(r'<br\s*/?>', ' ', s)
    s = re.sub(r'\*\*|__|\*', '', s)
    return re.sub(r'\s+', ' ', s).strip()


def preco(texto, exige_moeda=False):
    t = texto.replace(' ', '')
    m = re.search(r'(\d[\d.]*)₭', t) or (None if exige_moeda else re.search(r'(\d[\d.]*)', t))
    return int(m.group(1).replace('.', '')) if m else None


def raridade(texto):
    m = re.search(r'(Incomu[mn]|Comu[mn]|Rar[oa]|Épic[oa]|Lendári[oa]|Mític[oa])', texto or '')
    if not m:
        return None
    r = m.group(1)
    return {'Inc': 'Incomum', 'Com': 'Comum', 'Rar': 'Raro', 'Épi': 'Épico', 'Len': 'Lendário', 'Mít': 'Mítico'}[r[:3]]


inicio = next(i for i, l in enumerate(linhas) if re.match(r'^#\s+Equipamentos Iniciais', l))
itens, categoria, subtitulo, i = [], None, None, inicio
while i < len(linhas):
    t = linhas[i].strip()
    m = re.match(r'^(#{1,4})\s+(.+)$', t)
    if m and not t.startswith('#####'):
        nivel, titulo = len(m.group(1)), limpar(m.group(2))
        if nivel <= 3:
            categoria, subtitulo = titulo, None
        else:
            subtitulo = titulo
        i += 1
        continue
    if t.startswith('|') and i + 1 < len(linhas) and re.match(r'^\|[\s:|-]+\|$', linhas[i + 1].strip()):
        cab = [limpar(c) for c in t.strip('|').split('|')]
        col_preco = next((k for k, c in enumerate(cab) if re.search(r'Preço|Valor|^₭$', c, re.I)), None)
        preco_titulo = preco(subtitulo, exige_moeda=True) if subtitulo else None
        referencia = categoria and categoria.startswith('Faixa de Preço')
        j = i + 2
        while j < len(linhas) and linhas[j].strip().startswith('|'):
            cols = [c.strip() for c in linhas[j].strip().strip('|').split('|')]
            cols += [''] * (len(cab) - len(cols))
            partes_nome = re.split(r'<br\s*/?>', cols[0], maxsplit=1)
            nome = limpar(partes_nome[0])
            material = limpar(partes_nome[1]) if len(partes_nome) > 1 else ''
            if col_preco is not None:
                valor = preco(limpar(cols[col_preco]))
                rar = raridade(cols[col_preco]) or raridade(subtitulo) or raridade(' '.join(cols))
            else:
                valor = preco_titulo
                rar = raridade(subtitulo or '')
            if nome and valor is not None and not referencia and not re.match(r'^\+?\d', nome):
                if col_preco is None and subtitulo:
                    nome = f"{subtitulo.split('·')[0].strip()}: {nome}"
                desc = [f'{cab[k]}: {limpar(cols[k])}' for k in range(1, len(cab))
                        if k != col_preco and limpar(cols[k]) and limpar(cols[k]) not in ('—', '-')]
                if material:
                    desc.append(f'Material: {material}')
                itens.append({
                    'id': slug(f'{categoria}-{nome}'),
                    'nome': nome,
                    'categoria': categoria,
                    'descricao': ' · '.join(desc),
                    'preco': valor,
                    'raridade': rar,
                })
            j += 1
        i = j
        continue
    i += 1

vistos = set()
for it in itens:
    base, n = it['id'], 2
    while it['id'] in vistos:
        it['id'] = f'{base}-{n}'; n += 1
    vistos.add(it['id'])

json.dump(itens, open(saida, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
from collections import Counter
print(len(itens), 'itens', dict(Counter(i['categoria'] for i in itens)))
