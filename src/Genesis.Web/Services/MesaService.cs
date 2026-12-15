using Genesis.Web.Models;

namespace Genesis.Web.Services;

/// <summary>
/// Mesas (grupos de jogadores). O GM escolhe a "mesa atual": o chat, as rolagens e o combate
/// que ele vê e manda passam a ser dessa mesa. Null = todas as mesas.
/// </summary>
public sealed class MesaService
{
    private readonly DataApi _db;
    private readonly PerfilService _perfis;

    public List<Mesa> Mesas { get; private set; } = [];
    public bool Carregadas { get; private set; }
    public event Action? Mudou;

    public MesaService(DataApi db, PerfilService perfis)
    {
        _db = db;
        _perfis = perfis;
        _perfis.Mudou += () => { Carregadas = false; Mesas = []; };
    }

    /// <summary>Mesa que o GM está mestrando (null = todas). Para jogadores é sempre null.</summary>
    public Guid? Atual => _perfis.EhGm ? _perfis.Atual?.MesaAtual : null;

    public string? NomeAtual => Atual is Guid id ? Nome(id) : null;

    public string? Nome(Guid? id) => id is Guid g ? Mesas.FirstOrDefault(m => m.Id == g)?.Nome : null;

    /// <summary>Filtro PostgREST para listas do GM: a mesa atual e o que vale para todas.</summary>
    public string FiltroGm => Atual is Guid id ? $"&or=(mesa_id.is.null,mesa_id.eq.{id})" : "";

    public async Task CarregarAsync(bool forcar = false)
    {
        if (Carregadas && !forcar) return;
        Mesas = await _db.ListarAsync<Mesa>("mesas?select=id,nome,dia&order=criado_em.asc");
        Carregadas = true;
        Mudou?.Invoke();
    }

    public async Task TrocarAsync(Guid? mesa)
    {
        if (!_perfis.EhGm || _perfis.Atual is null) return;
        await _db.RpcAsync<int>("gm_mesa_atual", new { p_mesa = mesa });
        _perfis.Atual.MesaAtual = mesa;
        Mudou?.Invoke();
    }

    public async Task<Mesa?> CriarAsync(string nome)
    {
        var mesa = await _db.InserirAsync<Mesa>("mesas", new { nome = nome.Trim() });
        await CarregarAsync(true);
        return mesa;
    }

    public async Task RenomearAsync(Guid id, string nome)
    {
        await _db.AtualizarAsync($"mesas?id=eq.{id}", new { nome = nome.Trim() });
        await CarregarAsync(true);
    }

    public async Task ApagarAsync(Guid id)
    {
        await _db.ApagarAsync($"mesas?id=eq.{id}");
        if (_perfis.Atual is not null && _perfis.Atual.MesaAtual == id) _perfis.Atual.MesaAtual = null;
        await CarregarAsync(true);
    }
}
