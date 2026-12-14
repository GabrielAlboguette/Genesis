using Genesis.Web.Models;

namespace Genesis.Web.Services;

/// <summary>Classes, raças, cores e comidas (lidas do banco e guardadas em memória).</summary>
public sealed class CatalogoService(DataApi db)
{
    private List<Classe>? _classes;
    private List<Raca>? _racas;
    private List<SubRaca>? _subRacas;
    private List<Cor>? _cores;
    private List<Comida>? _comidas;

    public async Task<List<Classe>> ClassesAsync() =>
        _classes ??= await db.ListarAsync<Classe>("catalogo_classes?select=*&order=ordem");

    public async Task<List<Raca>> RacasAsync() =>
        _racas ??= await db.ListarAsync<Raca>("catalogo_racas?select=*&order=ordem");

    public async Task<List<SubRaca>> SubRacasAsync() =>
        _subRacas ??= await db.ListarAsync<SubRaca>("catalogo_subracas?select=*&order=ordem");

    public async Task DefinirSubRacaLiberadaAsync(string raca, string nome, bool liberada)
    {
        await db.AtualizarAsync(
            $"catalogo_subracas?raca=eq.{Uri.EscapeDataString(raca)}&nome=eq.{Uri.EscapeDataString(nome)}",
            new { liberada });
        _subRacas = null;
    }

    public async Task<List<Cor>> CoresAsync() =>
        _cores ??= await db.ListarAsync<Cor>("catalogo_cores?select=*&order=ordem");

    public async Task<List<Comida>> ComidasAsync() =>
        _comidas ??= await db.ListarAsync<Comida>("catalogo_comidas?select=id,nome,peso,fome,sede&order=nome");

    public async Task DefinirClasseLiberadaAsync(string nome, bool liberada)
    {
        await db.AtualizarAsync($"catalogo_classes?nome=eq.{Uri.EscapeDataString(nome)}", new { liberada });
        _classes = null;
    }

    public async Task DefinirClasseConjuradoraAsync(string nome, bool conjuradora)
    {
        await db.AtualizarAsync($"catalogo_classes?nome=eq.{Uri.EscapeDataString(nome)}", new { conjuradora });
        _classes = null;
    }

    public async Task DefinirRacaLiberadaAsync(string nome, bool liberada)
    {
        await db.AtualizarAsync($"catalogo_racas?nome=eq.{Uri.EscapeDataString(nome)}", new { liberada });
        _racas = null;
    }
}
