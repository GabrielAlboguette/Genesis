"""
Converte o markdown do Homebrewery em capítulos HTML para o site.

Uso:  python3 tools/gerar_livro.py <fonte.md> src/Genesis.Web/wwwroot/data/livro
(não use wwwroot/livro: a pasta conflitaria com a página /livro no GitHub Pages)
Gera: index.json (lista de capítulos) e <id>.html (um por capítulo).
Requer: pip install markdown
"""
import json, os, re, sys, unicodedata
import markdown

fonte, destino = sys.argv[1], sys.argv[2]
texto = open(fonte, encoding='utf-8').read().replace('\r\n', '\n')

GRUPOS = [
    ('Lore de Genesis', 'Introdução'),
    ('Sistema de Resolução', 'Regras'), ('Sistema de Testes', 'Regras'),
    ('Regras de Genesis', 'Regras'), ('Sistema de Ação', 'Regras'),
    ('Genesis', 'Cores e Chromancia'), ('Chromancia', 'Cores e Chromancia'),
    ('Sistema de Genesis', 'Feats'),
    ('Raças de Genesis', 'Raças'),
    ('Classes de Genesis', 'Classes'),
    ('Grimório de Genesis', 'Magias'),
    ('Loja de Genesis', 'Itens e Loja'), ('Itens Forjáveis', 'Itens e Loja'), ('Itens', 'Itens e Loja'),
]


def slug(s):
    s = unicodedata.normalize('NFKD', s).encode('ascii', 'ignore').decode().lower()
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')


def cabecalho(pagina):
    m = re.search(r'\{\{wide\s*\n\s*#####\s*(.+?)\s*\n\s*\}\}', pagina)
    return m.group(1).strip() if m else None


def capitulo(cab):
    a, _, b = (p.strip() for p in cab.partition('|'))
    grupo = next((g for k, g in GRUPOS if a == k), a)
    titulo = a if (not b or b.startswith('Genesis: Ascension')) else b
    return grupo, titulo


def converter_blocos(md):
    """{{classe,args ... }} do Homebrewery -> <div class="..."> com markdown dentro."""
    saida = []
    for linha in md.split('\n'):
        t = linha.strip()
        # bloco de uma linha: {{nome texto}}
        m1 = re.match(r'^\{\{([\w-]+)(?:,[^\s}]*)?\s+(.+)\}\}\s*$', t)
        if m1:
            saida += ['', f'<div class="hb-{m1.group(1)}" markdown="1">', '', m1.group(2), '', '</div>', '']
            continue
        m2 = re.match(r'^\{\{([\w-]+)((?:,[^\s]*)?)\s*(.*)$', t)
        if m2:
            classes = ' '.join('hb-' + c for c in [m2.group(1)] + [x for x in m2.group(2).split(',') if x and ':' not in x])
            saida += ['', f'<div class="{classes}" markdown="1">', '']
            if m2.group(3):
                saida.append(m2.group(3))
            continue
        if t == '}}':
            saida += ['', '</div>', '']
            continue
        saida.append(linha)
    return '\n'.join(saida)


def filtrar_imagens(pagina):
    """Mantém só as artes dos Personagens Notáveis (sem fundos e decorações)."""
    notavel = re.search(r'^#{1,4}\s.*Notáv', pagina, flags=re.M) or \
        re.search(r'^#\s+(Orkan de Ferro|Fenix)', pagina, flags=re.M)

    def trocar(m):
        url, attrs = m.group(2), m.group(3) or ''
        largura = re.search(r'width:\s*(\d+)px', attrs)
        fundo = largura and int(largura.group(1)) >= 900
        if notavel and url.startswith('http') and not fundo:
            return f'\n\n<img class="personagem" alt="{m.group(1)}" src="{url}">\n\n'
        return ''
    pagina = re.sub(r'<img\b[^>]*>', '', pagina)   # fundos de página em HTML
    return re.sub(r'!\[([^\]]*)\]\(([^)]*)\)\s*(\{[^}]*\})?', trocar, pagina)


def limpar(md):
    md = re.sub(r'\{\{wide\s*\n\s*#####\s*.+?\n\s*\}\}', '', md, count=1)       # cabeçalho da página
    md = re.sub(r'^\s*\{\{(pageNumber|footnote|skipCounting|resetCounting)[^\n]*\}\}\s*$', '', md, flags=re.M)
    md = re.sub(r'^\s*\\(column|page)\s*$', '', md, flags=re.M)
    md = re.sub(r'^\s*:\s*$', '', md, flags=re.M)                               # espaçadores
    md = re.sub(r'(!\[[^\]]*\]\([^)]*\))\{[^}]*\}', r'\1', md)                   # atributos de imagem
    md = re.sub(r'^(\s*)\{\{\s*$', r'\1', md, flags=re.M)
    # estilos inline do Homebrewery: {{font-family:X,color:Y texto}} -> texto
    md = re.sub(r'\{\{[\w-]+:[^\s}]*\s+(.*?)\}\}', r'\1', md, flags=re.S)
    md = re.sub(r'<div[^>]*class=[\'"]?(pageNumber|footnote)[^>]*>.*?</div>', '', md, flags=re.S)
    md = re.sub(r'^\s*&nbsp;\s*$', '', md, flags=re.M)
    # No Homebrewery uma lista pode vir colada no parágrafo; no Python-Markdown precisa de linha em branco antes
    linhas, saida = md.split('\n'), []
    item = re.compile(r'^\s*([-*+]|\d+\.)\s+')
    for i, l in enumerate(linhas):
        if item.match(l) and saida and saida[-1].strip() and not item.match(saida[-1]) and not saida[-1].startswith((' ', '\t')):
            saida.append('')
        saida.append(l)
    return converter_blocos('\n'.join(saida))


paginas = texto.split('\\page')
capitulos = []          # [{grupo, titulo, md}]
atual = None
for pagina in paginas:
    cab = cabecalho(pagina)
    if cab:
        grupo, titulo = capitulo(cab)
        if not atual or (atual['grupo'], atual['titulo']) != (grupo, titulo):
            atual = {'grupo': grupo, 'titulo': titulo, 'md': []}
            capitulos.append(atual)
    elif not atual:
        atual = {'grupo': 'Introdução', 'titulo': 'Genesis', 'md': []}
        capitulos.append(atual)
    atual['md'].append(limpar(filtrar_imagens(pagina)))

os.makedirs(destino, exist_ok=True)
for f in os.listdir(destino):
    if f.endswith('.html') or f == 'index.json':
        os.remove(os.path.join(destino, f))

indice, usados = [], set()
for cap in capitulos:
    cid = slug(f"{cap['grupo']}-{cap['titulo']}")
    while cid in usados:
        cid += '-2'
    usados.add(cid)
    html = markdown.markdown('\n\n'.join(cap['md']), extensions=['tables', 'md_in_html', 'sane_lists'])
    html = re.sub(r'<img ', '<img loading="lazy" ', html)
    html = re.sub(r'<div class="(hb-[^"]*)">\s*</div>', '', html)
    open(os.path.join(destino, f'{cid}.html'), 'w', encoding='utf-8').write(html)
    indice.append({'id': cid, 'grupo': cap['grupo'], 'titulo': cap['titulo']})

json.dump(indice, open(os.path.join(destino, 'index.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(f'{len(indice)} capítulos')
for c in indice:
    print(f"  {c['grupo']:<20} {c['titulo']}")
