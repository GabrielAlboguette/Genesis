using System.Net.Http.Json;
using Genesis.Web.Models;

namespace Genesis.Web.Services;

/// <summary>Habilidades do livro, lidas de wwwroot/data/skills.json.</summary>
public sealed class SkillService(HttpClient http)
{
    private List<Skill>? _todas;

    public async Task<List<Skill>> TodasAsync() =>
        _todas ??= await http.GetFromJsonAsync<List<Skill>>("data/skills.json", DataApi.Json) ?? [];

    public static IEnumerable<string> Subclasses(IEnumerable<Skill> todas, string? classe) =>
        todas.Where(s => s.Tipo == "subclasse" && s.Origem == classe && s.Sub is not null)
             .Select(s => s.Sub!).Distinct();

    public static IEnumerable<string> SubRacas(IEnumerable<Skill> todas, string? raca) =>
        todas.Where(s => s.Tipo == "subraca" && s.Origem == raca && s.Sub is not null)
             .Select(s => s.Sub!).Distinct();

    /// <summary>Nível de magia liberado: 1º no nv 1, 2º no nv 5, 3º no nv 10, 4º no nv 15.</summary>
    public static int NivelMagiaMaximo(int nivelPersonagem) =>
        nivelPersonagem >= 15 ? 4 : nivelPersonagem >= 10 ? 3 : nivelPersonagem >= 5 ? 2 : 1;
}
