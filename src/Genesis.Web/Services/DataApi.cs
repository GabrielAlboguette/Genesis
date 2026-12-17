using System.Net.Http.Json;
using System.Text.Json;

namespace Genesis.Web.Services;

/// <summary>
/// Acesso ao banco pela Neon Data API (REST compatível com PostgREST).
/// Toda requisição leva o JWT do usuário; quem decide o que ele vê são as regras (RLS) do banco.
/// </summary>
public sealed class DataApi
{
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower
    };

    private readonly HttpClient _http;
    private readonly AuthService _auth;
    private readonly string _baseUrl;

    public DataApi(HttpClient http, AuthService auth, string baseUrl)
    {
        _http = http;
        _auth = auth;
        _baseUrl = baseUrl.TrimEnd('/');
    }

    /// <summary>GET em uma tabela. Ex.: ListarAsync&lt;Perfil&gt;("perfis?select=*")</summary>
    public async Task<List<T>> ListarAsync<T>(string caminhoEConsulta)
    {
        using var req = await NovaRequisicaoAsync(HttpMethod.Get, caminhoEConsulta);
        using var resp = await _http.SendAsync(req);
        await GarantirSucessoAsync(resp);
        return await resp.Content.ReadFromJsonAsync<List<T>>(Json) ?? [];
    }

    /// <summary>INSERT devolvendo a linha criada.</summary>
    public async Task<T?> InserirAsync<T>(string tabela, object linha)
    {
        using var req = await NovaRequisicaoAsync(HttpMethod.Post, tabela);
        req.Headers.TryAddWithoutValidation("Prefer", "return=representation");
        req.Content = JsonContent.Create(linha, options: Json);
        using var resp = await _http.SendAsync(req);
        await GarantirSucessoAsync(resp);
        var linhas = await resp.Content.ReadFromJsonAsync<List<T>>(Json);
        return linhas is { Count: > 0 } ? linhas[0] : default;
    }

    /// <summary>UPDATE. Ex.: AtualizarAsync("fichas?id=eq.123", new { nivel = 2 })</summary>
    public async Task AtualizarAsync(string caminhoComFiltro, object campos)
    {
        using var req = await NovaRequisicaoAsync(HttpMethod.Patch, caminhoComFiltro);
        req.Headers.TryAddWithoutValidation("Prefer", "return=minimal");
        req.Content = JsonContent.Create(campos, options: Json);
        using var resp = await _http.SendAsync(req);
        await GarantirSucessoAsync(resp);
    }

    /// <summary>INSERT ou UPDATE pela chave primária.</summary>
    public async Task UpsertAsync(string tabela, object linha)
    {
        using var req = await NovaRequisicaoAsync(HttpMethod.Post, tabela);
        req.Headers.TryAddWithoutValidation("Prefer", "resolution=merge-duplicates,return=minimal");
        req.Content = JsonContent.Create(linha, options: Json);
        using var resp = await _http.SendAsync(req);
        await GarantirSucessoAsync(resp);
    }

    /// <summary>UPDATE devolvendo as linhas alteradas.</summary>
    public async Task<List<T>> AtualizarRetornandoAsync<T>(string caminhoComFiltro, object campos)
    {
        using var req = await NovaRequisicaoAsync(HttpMethod.Patch, caminhoComFiltro);
        req.Headers.TryAddWithoutValidation("Prefer", "return=representation");
        req.Content = JsonContent.Create(campos, options: Json);
        using var resp = await _http.SendAsync(req);
        await GarantirSucessoAsync(resp);
        return await resp.Content.ReadFromJsonAsync<List<T>>(Json) ?? [];
    }

    /// <summary>DELETE. Ex.: ApagarAsync("fichas?id=eq.123")</summary>
    public async Task ApagarAsync(string caminhoComFiltro)
    {
        using var req = await NovaRequisicaoAsync(HttpMethod.Delete, caminhoComFiltro);
        using var resp = await _http.SendAsync(req);
        await GarantirSucessoAsync(resp);
    }

    /// <summary>Chama uma função do banco. Ex.: RpcAsync&lt;Rolagem&gt;("rolar", new { p_ficha_id = ... })</summary>
    public async Task<T?> RpcAsync<T>(string funcao, object argumentos)
    {
        using var req = await NovaRequisicaoAsync(HttpMethod.Post, $"rpc/{funcao}");
        req.Content = JsonContent.Create(argumentos);
        using var resp = await _http.SendAsync(req);
        await GarantirSucessoAsync(resp);
        return await resp.Content.ReadFromJsonAsync<T>(Json);
    }

    /// <summary>Função do banco que também funciona sem login (ex.: cartão público do personagem).</summary>
    public async Task<T?> RpcPublicoAsync<T>(string funcao, object argumentos)
    {
        using var req = new HttpRequestMessage(HttpMethod.Post, $"{_baseUrl}/rpc/{funcao}");
        var jwt = _auth.Logado ? await _auth.ObterJwtAsync() : null;
        jwt ??= await _auth.ObterJwtAnonimoAsync();
        if (jwt is not null)
            req.Headers.TryAddWithoutValidation("Authorization", $"Bearer {jwt}");
        req.Content = JsonContent.Create(argumentos);
        using var resp = await _http.SendAsync(req);
        await GarantirSucessoAsync(resp);
        return await resp.Content.ReadFromJsonAsync<T>(Json);
    }

    private async Task<HttpRequestMessage> NovaRequisicaoAsync(HttpMethod metodo, string caminho)
    {
        var jwt = await _auth.ObterJwtAsync()
                  ?? throw new DataApiException("Sua sessão expirou. Entre de novo.");
        var req = new HttpRequestMessage(metodo, $"{_baseUrl}/{caminho.TrimStart('/')}");
        req.Headers.TryAddWithoutValidation("Authorization", $"Bearer {jwt}");
        return req;
    }

    private static async Task GarantirSucessoAsync(HttpResponseMessage resp)
    {
        if (resp.IsSuccessStatusCode) return;

        var corpo = await resp.Content.ReadAsStringAsync();
        string mensagem = corpo;
        string? codigo = null;
        try
        {
            using var doc = JsonDocument.Parse(corpo);
            if (doc.RootElement.TryGetProperty("message", out var m))
                mensagem = m.GetString() ?? corpo;
            if (doc.RootElement.TryGetProperty("code", out var c))
                codigo = c.GetString();
        }
        catch
        {
            // corpo não é JSON
        }

        // P0001 = aviso escrito por nós nas funções do banco: já é uma frase pronta para o jogador
        if (codigo == "P0001") throw new DataApiException(mensagem);
        if (codigo == "42501" || (int)resp.StatusCode == 403)
            throw new DataApiException("Você não tem permissão para fazer isso.");
        if ((int)resp.StatusCode == 401)
            throw new DataApiException("Sua sessão expirou. Entre de novo.");
        throw new DataApiException($"{(int)resp.StatusCode}: {mensagem}");
    }
}

public sealed class DataApiException(string mensagem) : Exception(mensagem);
