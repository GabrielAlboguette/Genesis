using Genesis.Web.Models;

namespace Genesis.Web.Services;

/// <summary>Perfil (jogador ou GM) de quem está logado. Cria o perfil no primeiro acesso.</summary>
public sealed class PerfilService
{
    private readonly AuthService _auth;
    private readonly DataApi _db;
    private Task<Perfil?>? _carregando;
    private string? _usuarioCarregado;

    public Perfil? Atual { get; private set; }
    public bool EhGm => Atual?.EhGm == true;
    public event Action? Mudou;

    public PerfilService(AuthService auth, DataApi db)
    {
        _auth = auth;
        _db = db;
        _auth.Mudou += () =>
        {
            if (_auth.Usuario?.Id != _usuarioCarregado)
            {
                Atual = null;
                _carregando = null;
                _usuarioCarregado = null;
                Mudou?.Invoke();
            }
        };
    }

    /// <summary>Troca o nome no perfil já carregado e avisa o topo do site.</summary>
    public void NomeMudou(string nome)
    {
        if (Atual is null) return;
        Atual.Nome = nome;
        Mudou?.Invoke();
    }

    /// <summary>Troca a foto no perfil já carregado e avisa o topo do site.</summary>
    public void FotoMudou(string? foto)
    {
        if (Atual is null) return;
        Atual.Foto = foto;
        Mudou?.Invoke();
    }

    public Task<Perfil?> GarantirAsync()
    {
        if (!_auth.Logado) return Task.FromResult<Perfil?>(null);
        return _carregando ??= CarregarAsync();
    }

    private async Task<Perfil?> CarregarAsync()
    {
        var usuario = _auth.Usuario!;
        try
        {
            var id = Uri.EscapeDataString(usuario.Id);
            var perfil = (await _db.ListarAsync<Perfil>($"perfis?select=*&user_id=eq.{id}")).FirstOrDefault();

            // Primeiro acesso: cria o próprio perfil (o banco só permite papel "jogador")
            perfil ??= await _db.InserirAsync<Perfil>("perfis", new
            {
                user_id = usuario.Id,
                nome = usuario.Nome,
                papel = "jogador"
            });

            Atual = perfil;
            _usuarioCarregado = usuario.Id;
            Mudou?.Invoke();
            return perfil;
        }
        catch
        {
            _carregando = null; // tenta de novo na próxima vez
            throw;
        }
    }
}
