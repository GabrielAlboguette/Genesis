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
                Novidades = 0;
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

    /// <summary>Comentários e elogios novos no meu perfil (mostrado no topo).</summary>
    public int Novidades { get; private set; }
    private DateTime _avisosEm = DateTime.MinValue;

    /// <summary>Confere as novidades no máximo uma vez por minuto (o banco é pago por uso).</summary>
    public async Task AtualizarNovidadesAsync(bool forcar = false)
    {
        if (!forcar && DateTime.UtcNow - _avisosEm < TimeSpan.FromMinutes(1)) return;
        _avisosEm = DateTime.UtcNow;
        try
        {
            var r = await _db.RpcAsync<AvisosResposta>("meus_avisos", new { });
            var total = (r?.Comentarios ?? 0) + (r?.Elogios ?? 0);
            if (total != Novidades) { Novidades = total; Mudou?.Invoke(); }
        }
        catch
        {
            // aviso é só conveniência
        }
    }

    /// <summary>Avisa a tela (pop-up) quando o jogador desbloqueia conquistas.</summary>
    public event Action<IReadOnlyList<string>>? ConquistasDesbloqueadas;
    private DateTime _conquistasEm = DateTime.MinValue;

    /// <summary>
    /// Pergunta ao banco se há conquistas novas. Na troca de página, no máximo a cada 30 s;
    /// depois de uma rolagem ou mensagem (forcar), a cada 4 s.
    /// </summary>
    public async Task ChecarConquistasAsync(bool forcar = false)
    {
        if (Atual is null || EhGm) return;
        var espera = forcar ? TimeSpan.FromSeconds(4) : TimeSpan.FromSeconds(30);
        if (DateTime.UtcNow - _conquistasEm < espera) return;
        _conquistasEm = DateTime.UtcNow;
        try
        {
            var novas = await _db.RpcAsync<List<string>>("checar_minhas_conquistas", new { });
            if (novas is { Count: > 0 }) ConquistasDesbloqueadas?.Invoke(novas);
        }
        catch
        {
            // conquista é só diversão: nunca atrapalha o jogo
        }
    }

    public void NovidadesVistas()
    {
        if (Novidades == 0) return;
        Novidades = 0;
        Mudou?.Invoke();
    }

    private sealed class AvisosResposta
    {
        public int Comentarios { get; set; }
        public int Elogios { get; set; }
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
