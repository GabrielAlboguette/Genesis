using System.Text.Json;

namespace Genesis.Web.Models;

/// <summary>Linha de "fichas_historico" (só o GM vê).</summary>
public sealed class HistoricoFicha
{
    public long Id { get; set; }
    public DateTimeOffset Quando { get; set; }
    public List<Mudanca> Mudancas { get; set; } = [];
    public PerfilNome? Perfis { get; set; }
}

public sealed class Mudanca
{
    public string Campo { get; set; } = "";
    public JsonElement? De { get; set; }
    public JsonElement? Para { get; set; }
    /// <summary>Listas (inventário, feats...) mostram só a quantidade de itens</summary>
    public bool? Lista { get; set; }

    private static readonly Dictionary<string, string> Nomes = new()
    {
        ["nome"] = "Nome", ["raca"] = "Raça", ["classe"] = "Classe principal", ["cor"] = "Cor", ["nivel"] = "Nível",
        ["korins"] = "Korins (₭)", ["hp_dano"] = "Dano no HP", ["hp_bonus"] = "Bônus de HP",
        ["barreira_dano"] = "Dano na Barreira", ["barreira_bonus"] = "Bônus de Barreira",
        ["sanidade_perda"] = "Perda de Sanidade", ["sanidade_bonus"] = "Bônus de Sanidade",
        ["pontos_extras"] = "Pontos extras", ["sub_raca"] = "Sub-raça", ["subclasse"] = "Subclasse",
        ["classes"] = "Classes", ["pericias"] = "Perícias proficientes", ["feats"] = "Feats", ["magias"] = "Magias",
        ["inventario"] = "Inventário", ["contatos"] = "Contatos", ["equipamentos"] = "Equipamentos",
        ["anotacoes"] = "Anotações", ["passiva_unica"] = "Passiva única", ["retrato_url"] = "Link do retrato",
        ["exaustao"] = "Exaustão", ["fome"] = "Fome", ["sede"] = "Sede", ["movimento"] = "Movimento",
        ["afinidade"] = "Afinidade", ["alias"] = "Alias", ["altura"] = "Altura", ["peso_personagem"] = "Peso",
        ["idade"] = "Idade", ["nascimento"] = "Nascimento", ["alinhamento"] = "Alinhamento",
    };

    public string Rotulo
    {
        get
        {
            if (Campo.StartsWith("atributos.")) return Campo[10..];
            if (Campo.StartsWith("pd_usados.")) return "P.D. usados";
            return Nomes.GetValueOrDefault(Campo, Campo);
        }
    }

    public string Texto
    {
        get
        {
            string V(JsonElement? e) => e is null || e.Value.ValueKind is JsonValueKind.Null or JsonValueKind.Undefined
                ? "—"
                : e.Value.ValueKind == JsonValueKind.String ? Curto(e.Value.GetString() ?? "") : e.Value.ToString();
            if (Lista == true) return $"{V(De)} → {V(Para)} itens";
            if (Para?.ValueKind == JsonValueKind.String && Para.Value.GetString() == "alterado" && De is null) return "alterado";
            return $"{V(De)} → {V(Para)}";
        }
    }

    private static string Curto(string s) => s.Length > 40 ? s[..40] + "…" : s;
}
