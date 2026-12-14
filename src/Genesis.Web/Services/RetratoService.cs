using Genesis.Web.Models;

namespace Genesis.Web.Services;

/// <summary>Retratos enviados pelo site (tabela "retratos", imagem já reduzida pelo navegador).</summary>
public sealed class RetratoService(DataApi db)
{
    private sealed class Linha
    {
        public Guid FichaId { get; set; }
        public string Imagem { get; set; } = "";
    }

    public async Task<string?> ObterAsync(Guid fichaId) =>
        (await db.ListarAsync<Linha>($"retratos?select=ficha_id,imagem&ficha_id=eq.{fichaId}")).FirstOrDefault()?.Imagem;

    public async Task<Dictionary<Guid, string>> ObterVariosAsync(IEnumerable<Guid> ids)
    {
        var lista = ids.Distinct().ToList();
        if (lista.Count == 0) return [];
        var linhas = await db.ListarAsync<Linha>($"retratos?select=ficha_id,imagem&ficha_id=in.({string.Join(",", lista)})");
        return linhas.ToDictionary(l => l.FichaId, l => l.Imagem);
    }

    public Task SalvarAsync(Guid fichaId, string imagem) =>
        db.UpsertAsync("retratos", new { ficha_id = fichaId, imagem });

    public Task RemoverAsync(Guid fichaId) =>
        db.ApagarAsync($"retratos?ficha_id=eq.{fichaId}");

    /// <summary>Imagem enviada, senão o link colado na ficha, senão nada.</summary>
    public static string? Escolher(string? enviada, string? link) =>
        !string.IsNullOrEmpty(enviada) ? enviada : string.IsNullOrWhiteSpace(link) ? null : link;
}
