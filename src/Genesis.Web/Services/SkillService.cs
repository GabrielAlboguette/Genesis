using System.Net.Http.Json;
using Genesis.Web.Models;

namespace Genesis.Web.Services;

/// <summary>Habilidades do livro, lidas de wwwroot/data/skills.json.</summary>
public sealed class SkillService(HttpClient http)
{
    private List<Skill>? _todas;
    private Dictionary<string, MarcosClasse>? _progressao;
    private List<ItemLoja>? _loja;

    /// <summary>Itens da Loja de Genesis (data/loja.json)</summary>
    public async Task<List<ItemLoja>> LojaAsync() =>
        _loja ??= await http.GetFromJsonAsync<List<ItemLoja>>("data/loja.json", DataApi.Json) ?? [];

    /// <summary>Em que nível de cada classe se escolhe feat e subclasse (data/progressao.json)</summary>
    public async Task<Dictionary<string, MarcosClasse>> ProgressaoAsync() =>
        _progressao ??= await http.GetFromJsonAsync<Dictionary<string, MarcosClasse>>("data/progressao.json", DataApi.Json) ?? [];

    public async Task<List<Skill>> TodasAsync()
    {
        if (_todas is not null) return _todas;
        var lista = await http.GetFromJsonAsync<List<Skill>>("data/skills.json", DataApi.Json) ?? [];
        // Habilidades que não estão no texto do livro (ex.: Multicast). Este arquivo não é
        // sobrescrito pelo "Atualizar livro"; se o livro passar a ter a mesma habilidade, vale a do livro.
        try
        {
            var extras = await http.GetFromJsonAsync<List<Skill>>("data/skills-extras.json", DataApi.Json) ?? [];
            lista.AddRange(extras.Where(e => lista.All(x => x.Id != e.Id && !(x.Nome == e.Nome && x.Origem == e.Origem))));
        }
        catch
        {
            // sem extras: segue só com o livro
        }
        // Regra da mesa: toda magia (1º ao 4º nível) tem 1 P.D. Truques são livres.
        foreach (var magia in lista.Where(x => x.Tipo == "magia" && x.Nivel > 0 && x.Pd is null))
            magia.Pd = 1;
        return _todas = lista;
    }

    public static IEnumerable<string> Subclasses(IEnumerable<Skill> todas, string? classe) =>
        todas.Where(s => s.Tipo == "subclasse" && s.Origem == classe && s.Sub is not null)
             .Select(s => s.Sub!).Distinct();

    public static IEnumerable<string> SubRacas(IEnumerable<Skill> todas, string? raca) =>
        todas.Where(s => s.Tipo == "subraca" && s.Origem == raca && s.Sub is not null)
             .Select(s => s.Sub!).Distinct();

    public sealed class MarcosClasse
    {
        public List<int> Feats { get; set; } = [];
        public int? Subclasse { get; set; }
    }

    /// <summary>Nível de magia liberado: 1º no nv 1, 2º no nv 5, 3º no nv 10, 4º no nv 15.</summary>
    public static int NivelMagiaMaximo(int nivelPersonagem) =>
        nivelPersonagem >= 15 ? 4 : nivelPersonagem >= 10 ? 3 : nivelPersonagem >= 5 ? 2 : 1;
}
