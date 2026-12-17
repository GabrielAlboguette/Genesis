// Gênesis: Ascension — Worker do Cloudflare
// 1) serve o site (Blazor) com qualquer endereço abrindo o app (status 200);
// 2) /api/discord: posta a rolagem no Discord sem que o navegador veja o link do webhook;
// 3) /cartao/<id>: devolve a página com a prévia do personagem para o Discord (og:title, og:image...).

const DATA_API = "https://ep-broad-grass-b6gw7df8.apirest.c-2.sa-east-1.aws.neon.tech/neondb/rest/v1";
const AUTH = "https://ep-broad-grass-b6gw7df8.neonauth.c-2.sa-east-1.aws.neon.tech/neondb/auth";

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);

    if (url.pathname === "/api/discord") {
      if (request.method !== "POST") return new Response("Use POST", { status: 405 });
      return discord(request, env);
    }

    const retrato = url.pathname.match(/^\/cartao\/([0-9a-f-]{36})\/retrato$/i);
    if (retrato && request.method === "GET") return retratoDoCartao(retrato[1], ctx);

    const cartao = url.pathname.match(/^\/cartao\/([0-9a-f-]{36})\/?$/i);
    if (cartao && request.method === "GET") return paginaDoCartao(request, env, url, cartao[1], ctx);

    return env.ASSETS.fetch(request);
  },
};

// ---------------------------------------------------------------- Discord
async function discord(request, env) {
  const auth = request.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ")) return new Response(null, { status: 401 });
  let id;
  try { id = Number((await request.json()).id); } catch { id = NaN; }
  if (!Number.isSafeInteger(id) || id <= 0) return new Response(null, { status: 400 });

  // o banco confere a chave, se a rolagem é de quem chamou, pública, recente e ainda não enviada
  const r = await fetch(`${DATA_API}/rpc/discord_preparar`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: auth },
    body: JSON.stringify({ p_rolagem: id, p_chave: env.DISCORD_CHAVE }),
  });
  if (!r.ok) return new Response(null, { status: 502 });
  const d = await r.json();
  if (!d || !d.webhook) return new Response(null, { status: 204 });
  if (!/^https:\/\/(discord|discordapp)\.com\/api\/webhooks\//.test(d.webhook)) return new Response(null, { status: 204 });

  const critico = d.d20 === 20, falha = d.d20 === 1;
  const destaque = critico ? " — **20 natural!**" : falha ? " — **1 natural**" : "";
  const dados = Array.isArray(d.dados) ? d.dados.join(", ") : "";
  const corpo = {
    username: "Gênesis: Ascension",
    allowed_mentions: { parse: [] },
    embeds: [{
      title: `🎲 ${d.personagem} — ${d.rotulo}`.slice(0, 250),
      description: `**${d.total}**${destaque}\n\`${d.expressao}\` · dados [${dados}]`.slice(0, 1000),
      color: critico ? 0x5fd38d : falha ? 0xff7a7a : 0xc9a24d,
    }],
  };
  const resp = await fetch(d.webhook, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(corpo) });
  return new Response(null, { status: resp.ok ? 204 : 502 });
}

// ---------------------------------------------------------------- Cartão do personagem
async function tokenAnonimo() {
  const r = await fetch(`${AUTH}/token/anonymous`);
  if (!r.ok) return null;
  const j = await r.json();
  return j.token || null;
}

async function dadosDoCartao(id, ctx) {
  const cache = caches.default;
  const chave = new Request(`https://cache.genesis/cartao/${id}`);
  const salvo = await cache.match(chave);
  if (salvo) return salvo.json();
  const token = await tokenAnonimo();
  if (!token) return null;
  const r = await fetch(`${DATA_API}/rpc/cartao_personagem`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
    body: JSON.stringify({ p_id: id }),
  });
  if (!r.ok) return null;
  const c = await r.json();
  const dados = c && c.publico ? c : null;
  ctx.waitUntil(cache.put(chave, new Response(JSON.stringify(dados), {
    headers: { "Content-Type": "application/json", "Cache-Control": "max-age=300" },
  })));
  return dados;
}

const CORES = {
  "Prata Harmoniosa": "#c0c7d6", "Preto Vanta": "#3a3a46", "Branco Sagrado": "#f4f1e8", "Rosa Estelar": "#ff8fc8",
  "Roxo Maníaco": "#9b5cf0", "Verde Incansável": "#5fd38d", "Cinza Nebuloso": "#9a9aa8", "Azul Lunar": "#6fa8ff",
  "Vermelho Escarlate": "#e04848", "Amarelo Gritante": "#ffd84a", "Laranja Borrado": "#ff9a4a", "Octarina Exaltada": "#c6ff4a",
  "Espelhado Invertido": "#b8d8e8", "Metálico Bruto": "#8c8f99", "Dourado": "#e6c77a",
};

function textoClasses(c) {
  if (Array.isArray(c.classes) && c.classes.length) {
    const partes = c.classes.map(x => `${x.nome || x.classe || ""} ${x.nivel || ""}`.trim()).filter(Boolean);
    if (partes.length) return partes.join(" / ");
  }
  return c.classe || "";
}

async function paginaDoCartao(request, env, url, id, ctx) {
  const pagina = await env.ASSETS.fetch(new Request(new URL("/", url), request));
  let c = null;
  try { c = await dadosDoCartao(id, ctx); } catch { c = null; }
  if (!c) return pagina;

  const titulo = `${c.nome || "Personagem"}${c.alias ? ` “${c.alias}”` : ""} — Gênesis: Ascension`;
  const linha = [c.nivel ? `Nível ${c.nivel}` : "", c.raca, textoClasses(c), c.cor].filter(Boolean).join(" · ");
  const historia = (c.historia || "").replace(/[*_#>`-]/g, "").replace(/\s+/g, " ").trim();
  const descricao = (historia ? `${linha}\n${historia}` : linha).slice(0, 300);
  const imagem = c.retrato
    ? (String(c.retrato).startsWith("data:") ? `${url.origin}/cartao/${id}/retrato` : c.retrato)
    : null;
  const metas = [
    ["og:title", titulo], ["og:description", descricao], ["og:type", "profile"], ["og:url", url.href],
    ["og:site_name", "Gênesis: Ascension"], ["twitter:card", imagem ? "summary_large_image" : "summary"],
    ...(imagem ? [["og:image", imagem]] : []),
  ];
  const html = metas.map(([p, v]) => `<meta property="${p}" content="${esc(v)}">`).join("")
    + `<meta name="description" content="${esc(descricao)}">`
    + (CORES[c.cor] ? `<meta name="theme-color" content="${CORES[c.cor]}">` : "");

  return new HTMLRewriter()
    .on("title", { element(e) { e.setInnerContent(titulo); } })
    .on("head", { element(e) { e.append(html, { html: true }); } })
    .transform(pagina);
}

async function retratoDoCartao(id, ctx) {
  const c = await dadosDoCartao(id, ctx);
  const m = c && typeof c.retrato === "string" && c.retrato.match(/^data:(image\/[a-z+.-]+);base64,(.+)$/i);
  if (!m) return new Response("Sem retrato", { status: 404 });
  const bytes = Uint8Array.from(atob(m[2]), ch => ch.charCodeAt(0));
  return new Response(bytes, { headers: { "Content-Type": m[1], "Cache-Control": "public, max-age=300" } });
}

function esc(s) {
  return String(s).replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}
