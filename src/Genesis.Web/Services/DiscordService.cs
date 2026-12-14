using System.Net.Http.Json;
using Genesis.Web.Models;

namespace Genesis.Web.Services;

/// <summary>
/// Manda as rolagens públicas para um canal do Discord (webhook configurado pelo Mestre).
/// Rolagens secretas e de NPC nunca são enviadas.
/// </summary>
public sealed class DiscordService(DataApi db)
{
    private readonly HttpClient _http = new();
    private string? _webhook;
    private bool _carregado;

    public async Task<string?> WebhookAsync(bool recarregar = false)
    {
        if (_carregado && !recarregar) return _webhook;
        try
        {
            _webhook = await db.RpcAsync<string?>("discord_webhook", new { });
        }
        catch
        {
            _webhook = null;
        }
        _carregado = true;
        return _webhook;
    }

    public async Task<string?> EnviarRolagemAsync(Rolagem r, string personagem)
    {
        if (r.Oculta || r.Secreta || r.NpcId is not null) return null;
        var url = await WebhookAsync();
        if (string.IsNullOrWhiteSpace(url)) return null;

        var destaque = r.Critico ? " — **20 natural!**" : r.FalhaCritica ? " — **1 natural**" : "";
        return await PostarAsync(url, new
        {
            username = "Gênesis: Ascension",
            embeds = new[]
            {
                new
                {
                    title = $"🎲 {personagem} — {r.Rotulo}",
                    description = $"**{r.Total}**{destaque}\n`{r.Expressao}` · dados [{r.DadosTexto}]",
                    color = r.Critico ? 0x5FD38D : r.FalhaCritica ? 0xFF7A7A : 0xC9A24D
                }
            }
        });
    }

    public Task<string?> TestarAsync(string url) => PostarAsync(url, new
    {
        username = "Gênesis: Ascension",
        content = "✅ O site do Gênesis está conectado a este canal. As rolagens dos jogadores vão aparecer aqui."
    });

    /// <summary>Devolve null se deu certo, ou a mensagem de erro.</summary>
    private async Task<string?> PostarAsync(string url, object corpo)
    {
        try
        {
            using var resp = await _http.PostAsJsonAsync(url, corpo);
            return resp.IsSuccessStatusCode ? null : $"Discord respondeu {(int)resp.StatusCode}";
        }
        catch (Exception ex)
        {
            return ex.Message;
        }
    }
}
