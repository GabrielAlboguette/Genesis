using System.Net.Http.Json;
using Genesis.Web.Models;

namespace Genesis.Web.Services;

/// <summary>
/// Manda as rolagens públicas para um canal do Discord (webhook configurado pelo Mestre).
/// Rolagens secretas e de NPC nunca são enviadas.
/// </summary>
public sealed class DiscordService(DataApi db, AuthService auth, Microsoft.AspNetCore.Components.NavigationManager nav)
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

    /// <summary>
    /// Pede ao Worker do Cloudflare (/api/discord) para postar a rolagem.
    /// O link do webhook fica só no banco: o navegador do jogador nunca o vê.
    /// </summary>
    public async Task EnviarRolagemAsync(Rolagem r)
    {
        if (r.Oculta || r.Secreta || r.NpcId is not null || r.Id <= 0) return;
        try
        {
            var jwt = await auth.ObterJwtAsync();
            if (jwt is null) return;
            using var req = new HttpRequestMessage(HttpMethod.Post, nav.ToAbsoluteUri("api/discord"))
            {
                Content = JsonContent.Create(new { id = r.Id })
            };
            req.Headers.TryAddWithoutValidation("Authorization", $"Bearer {jwt}");
            using var _ = await _http.SendAsync(req);
        }
        catch
        {
            // sem Discord não é motivo para atrapalhar a rolagem
        }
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
