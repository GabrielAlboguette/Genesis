using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Components.WebAssembly.Http;
using Microsoft.JSInterop;

namespace Genesis.Web.Services;

/// <summary>Usuário logado (vem do Neon Auth).</summary>
public sealed record UsuarioLogado(string Id, string Email, string Nome);

/// <summary>
/// Login pelo Neon Auth (Managed Better Auth), via REST.
/// - Sessão: cookie do Neon Auth e, quando o servidor devolver, um token de sessão
///   guardado no navegador (funciona mesmo quando o navegador bloqueia cookies de terceiros).
/// - JWT: token curto (~15 min) usado na Data API; renovado sozinho.
/// </summary>
public sealed class AuthService
{
    private const string ChaveToken = "genesis.sessao";

    private readonly HttpClient _http;
    private readonly IJSRuntime _js;
    private readonly string _authUrl;

    private string? _tokenSessao;
    private string? _jwt;
    private DateTimeOffset _jwtExpira = DateTimeOffset.MinValue;

    public UsuarioLogado? Usuario { get; private set; }
    public bool Logado => Usuario is not null;
    public event Action? Mudou;

    public AuthService(HttpClient http, IJSRuntime js, string authUrl)
    {
        _http = http;
        _js = js;
        _authUrl = authUrl.TrimEnd('/');
    }

    public async Task InicializarAsync()
    {
        try
        {
            _tokenSessao = await _js.InvokeAsync<string?>("localStorage.getItem", ChaveToken);
        }
        catch
        {
            _tokenSessao = null;
        }

        await AtualizarSessaoAsync();
    }

    public Task<string?> EntrarAsync(string email, string senha) =>
        EnviarAsync("/sign-in/email", new { email, password = senha });

    public Task<string?> CriarContaAsync(string nome, string email, string senha) =>
        EnviarAsync("/sign-up/email", new { name = nome, email, password = senha });

    /// <summary>
    /// Envia o e-mail de redefinição. O link do e-mail leva o jogador para
    /// <paramref name="enderecoRetorno"/>?token=... (precisa ser um domínio confiável no Neon Auth).
    /// </summary>
    public async Task<string?> PedirRedefinicaoSenhaAsync(string email, string enderecoRetorno)
    {
        var corpo = new { email, redirectTo = enderecoRetorno };
        var (ok, status, erro) = await PostarAsync("/request-password-reset", corpo);
        if (!ok && status == 404) // nome antigo do endpoint em versões anteriores do Better Auth
            (ok, _, erro) = await PostarAsync("/forget-password", corpo);
        return ok ? null : erro;
    }

    /// <summary>Define a nova senha usando o token que veio no link do e-mail.</summary>
    public async Task<string?> RedefinirSenhaAsync(string token, string novaSenha)
    {
        var (ok, _, erro) = await PostarAsync("/reset-password", new { token, newPassword = novaSenha });
        return ok ? null : erro;
    }

    /// <summary>Troca a senha de quem está logado e encerra as sessões em outros aparelhos.</summary>
    public async Task<string?> TrocarSenhaAsync(string senhaAtual, string novaSenha)
    {
        var (ok, _, erro) = await PostarAsync("/change-password",
            new { currentPassword = senhaAtual, newPassword = novaSenha, revokeOtherSessions = true });
        if (!ok) return erro;

        _jwt = null;
        await AtualizarSessaoAsync();
        return null;
    }

    public async Task SairAsync()
    {
        try
        {
            using var req = NovaRequisicao(HttpMethod.Post, "/sign-out");
            req.Content = JsonContent.Create(new { });
            using var _ = await _http.SendAsync(req);
        }
        catch
        {
            // mesmo se a chamada falhar, limpamos a sessão local
        }

        await GuardarTokenAsync(null);
        _jwt = null;
        Usuario = null;
        Mudou?.Invoke();
    }

    /// <summary>JWT válido para a Data API, ou null se não estiver logado.</summary>
    private string? _jwtAnonimo;
    private DateTimeOffset _jwtAnonimoExpira;

    /// <summary>Token de visitante (sem login), para páginas públicas como o Cartão do personagem.</summary>
    public async Task<string?> ObterJwtAnonimoAsync()
    {
        if (_jwtAnonimo is not null && DateTimeOffset.UtcNow < _jwtAnonimoExpira) return _jwtAnonimo;
        try
        {
            using var req = NovaRequisicao(HttpMethod.Get, "/token/anonymous");
            using var resp = await _http.SendAsync(req);
            if (!resp.IsSuccessStatusCode) return null;
            var corpo = await resp.Content.ReadFromJsonAsync<RespostaToken>();
            if (string.IsNullOrWhiteSpace(corpo?.Token)) return null;
            _jwtAnonimo = corpo.Token;
            _jwtAnonimoExpira = DateTimeOffset.UtcNow.AddMinutes(30);
            return _jwtAnonimo;
        }
        catch
        {
            return null;
        }
    }

    public async Task<string?> ObterJwtAsync()
    {
        if (_jwt is not null && DateTimeOffset.UtcNow < _jwtExpira.AddSeconds(-60))
            return _jwt;

        await AtualizarSessaoAsync();
        if (_jwt is not null)
            return _jwt;

        // Plano B: endpoint /token do Better Auth
        try
        {
            using var req = NovaRequisicao(HttpMethod.Get, "/token");
            using var resp = await _http.SendAsync(req);
            if (resp.IsSuccessStatusCode)
            {
                var corpo = await resp.Content.ReadFromJsonAsync<RespostaToken>();
                if (!string.IsNullOrWhiteSpace(corpo?.Token))
                    DefinirJwt(corpo.Token);
            }
        }
        catch
        {
            // sem token
        }

        return _jwt;
    }

    public async Task AtualizarSessaoAsync()
    {
        var antes = Usuario;
        try
        {
            using var req = NovaRequisicao(HttpMethod.Get, "/get-session");
            using var resp = await _http.SendAsync(req);

            if (resp.Headers.TryGetValues("set-auth-jwt", out var jwts))
            {
                var jwt = jwts.FirstOrDefault();
                if (!string.IsNullOrWhiteSpace(jwt))
                    DefinirJwt(jwt);
            }

            var texto = resp.IsSuccessStatusCode ? await resp.Content.ReadAsStringAsync() : "";
            Usuario = LerUsuario(texto);
        }
        catch
        {
            Usuario = null;
        }

        if (Usuario is null)
            _jwt = null;

        if (antes != Usuario)
            Mudou?.Invoke();
    }

    // ------------------------------------------------------------------

    private async Task<string?> EnviarAsync(string caminho, object corpo)
    {
        try
        {
            using var req = NovaRequisicao(HttpMethod.Post, caminho);
            req.Content = JsonContent.Create(corpo);
            using var resp = await _http.SendAsync(req);

            if (!resp.IsSuccessStatusCode)
                return TraduzirErro(await resp.Content.ReadAsStringAsync());

            if (resp.Headers.TryGetValues("set-auth-token", out var tokens))
                await GuardarTokenAsync(tokens.FirstOrDefault());

            _jwt = null;
            await AtualizarSessaoAsync();

            return Logado
                ? null
                : "Entrou, mas o navegador não manteve a sessão. Verifique se cookies não estão bloqueados.";
        }
        catch (Exception ex)
        {
            return $"Não foi possível falar com o servidor de login: {ex.Message}";
        }
    }

    private async Task<(bool Ok, int Status, string? Erro)> PostarAsync(string caminho, object corpo)
    {
        try
        {
            using var req = NovaRequisicao(HttpMethod.Post, caminho);
            req.Content = JsonContent.Create(corpo);
            using var resp = await _http.SendAsync(req);

            if (resp.Headers.TryGetValues("set-auth-token", out var tokens))
                await GuardarTokenAsync(tokens.FirstOrDefault());

            return resp.IsSuccessStatusCode
                ? (true, (int)resp.StatusCode, null)
                : (false, (int)resp.StatusCode, TraduzirErro(await resp.Content.ReadAsStringAsync()));
        }
        catch (Exception ex)
        {
            return (false, 0, $"Não foi possível falar com o servidor de login: {ex.Message}");
        }
    }

    private HttpRequestMessage NovaRequisicao(HttpMethod metodo, string caminho)
    {
        var req = new HttpRequestMessage(metodo, _authUrl + caminho);
        req.SetBrowserRequestCredentials(BrowserRequestCredentials.Include);
        if (!string.IsNullOrEmpty(_tokenSessao))
            req.Headers.TryAddWithoutValidation("Authorization", $"Bearer {_tokenSessao}");
        return req;
    }

    private async Task GuardarTokenAsync(string? token)
    {
        _tokenSessao = string.IsNullOrWhiteSpace(token) ? null : token;
        try
        {
            if (_tokenSessao is null)
                await _js.InvokeVoidAsync("localStorage.removeItem", ChaveToken);
            else
                await _js.InvokeVoidAsync("localStorage.setItem", ChaveToken, _tokenSessao);
        }
        catch
        {
            // localStorage indisponível: segue só com cookie
        }
    }

    private void DefinirJwt(string jwt)
    {
        _jwt = jwt;
        _jwtExpira = LerExpiracao(jwt) ?? DateTimeOffset.UtcNow.AddMinutes(10);
    }

    private static DateTimeOffset? LerExpiracao(string jwt)
    {
        try
        {
            var partes = jwt.Split('.');
            if (partes.Length < 2) return null;
            var b64 = partes[1].Replace('-', '+').Replace('_', '/');
            b64 = b64.PadRight(b64.Length + (4 - b64.Length % 4) % 4, '=');
            using var doc = JsonDocument.Parse(Encoding.UTF8.GetString(Convert.FromBase64String(b64)));
            return doc.RootElement.TryGetProperty("exp", out var exp)
                ? DateTimeOffset.FromUnixTimeSeconds(exp.GetInt64())
                : null;
        }
        catch
        {
            return null;
        }
    }

    private static UsuarioLogado? LerUsuario(string json)
    {
        if (string.IsNullOrWhiteSpace(json) || json.Trim() == "null")
            return null;
        try
        {
            using var doc = JsonDocument.Parse(json);
            if (!doc.RootElement.TryGetProperty("user", out var u) || u.ValueKind != JsonValueKind.Object)
                return null;

            var id = u.TryGetProperty("id", out var v1) ? v1.GetString() : null;
            if (string.IsNullOrEmpty(id)) return null;
            var email = u.TryGetProperty("email", out var v2) ? v2.GetString() ?? "" : "";
            var nome = u.TryGetProperty("name", out var v3) ? v3.GetString() ?? "" : "";
            return new UsuarioLogado(id, email, string.IsNullOrWhiteSpace(nome) ? email : nome);
        }
        catch
        {
            return null;
        }
    }

    private static string TraduzirErro(string json)
    {
        string? codigo = null, mensagem = null;
        try
        {
            using var doc = JsonDocument.Parse(json);
            if (doc.RootElement.TryGetProperty("code", out var c)) codigo = c.GetString();
            if (doc.RootElement.TryGetProperty("message", out var m)) mensagem = m.GetString();
        }
        catch
        {
            // corpo não é JSON
        }

        return codigo switch
        {
            "INVALID_EMAIL_OR_PASSWORD" => "E-mail ou senha incorretos.",
            "USER_ALREADY_EXISTS" or "USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL" => "Já existe uma conta com esse e-mail.",
            "PASSWORD_TOO_SHORT" => "Senha muito curta (mínimo de 8 caracteres).",
            "PASSWORD_TOO_LONG" => "Senha muito longa.",
            "INVALID_EMAIL" => "E-mail inválido.",
            "INVALID_TOKEN" => "Este link de redefinição é inválido ou já expirou (vale por 1 hora). Peça um novo.",
            "INVALID_PASSWORD" => "A senha atual está incorreta.",
            "CREDENTIAL_ACCOUNT_NOT_FOUND" => "Essa conta não usa senha.",
            "BANNED_USER" => "Esta conta foi suspensa pelo Mestre. Se acha que foi engano, fale com ele.",
            _ when mensagem?.Contains("banned", StringComparison.OrdinalIgnoreCase) == true
                => "Esta conta foi suspensa pelo Mestre. Se acha que foi engano, fale com ele.",
            _ => mensagem ?? "Não foi possível concluir. Tente de novo."
        };
    }

    private sealed class RespostaToken
    {
        [JsonPropertyName("token")]
        public string? Token { get; set; }
    }
}
