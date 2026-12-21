namespace Genesis.Web.Models;

/// <summary>Linha da tabela "fichas".</summary>
public sealed class Ficha
{
    public Guid Id { get; set; }
    public string DonoId { get; set; } = "";
    public string NomePersonagem { get; set; } = "";
    public string? Raca { get; set; }
    public string? Classe { get; set; }
    public string? Cor { get; set; }
    public int Nivel { get; set; } = 1;
    public FichaDados Dados { get; set; } = new();
    public DateTimeOffset AtualizadoEm { get; set; }
    public Guid? MesaId { get; set; }

    /// <summary>Vem de "fichas?select=*,perfis(nome)" (nome do jogador).</summary>
    public PerfilNome? Perfis { get; set; }

    /// <summary>Só nas listas: "retrato:dados->>retrato_url"</summary>
    public string? Retrato { get; set; }
    /// <summary>Vem de "enquadre:dados->retrato_enquadre" na lista de fichas</summary>
    public RetratoEnquadre? Enquadre { get; set; }

    /// <summary>Só nas listas: "classes_resumo:dados->classes"</summary>
    public List<ClasseNivel>? ClassesResumo { get; set; }

    public static string TextoClasses(IEnumerable<ClasseNivel>? classes, string? classe, int nivel)
    {
        var lista = classes?.Where(c => !string.IsNullOrEmpty(c.Classe)).ToList();
        return lista is { Count: > 0 }
            ? string.Join(" / ", lista.Select(c => $"{c.Classe} {c.Nivel}"))
            : string.IsNullOrEmpty(classe) ? "" : $"{classe} {nivel}";
    }

    /// <summary>
    /// Multiclasse: a primeira classe da lista é a principal (conta para o HP)
    /// e o nível do personagem é a soma dos níveis das classes.
    /// </summary>
    public void SincronizarClasses()
    {
        var d = Dados;
        if (d.Classes.Count == 0 && !string.IsNullOrEmpty(Classe))
            d.Classes.Add(new ClasseNivel { Classe = Classe, Nivel = Math.Max(1, Nivel), Subclasse = d.Subclasse ?? "" });

        foreach (var c in d.Classes)
            c.Nivel = Math.Max(1, c.Nivel);

        var validas = d.Classes.Where(c => !string.IsNullOrEmpty(c.Classe)).ToList();
        Classe = validas.FirstOrDefault()?.Classe;
        Nivel = Math.Max(1, validas.Sum(c => c.Nivel));
        d.Subclasse = validas.FirstOrDefault()?.Subclasse ?? "";
    }
}

public sealed class ClasseNivel
{
    public string Classe { get; set; } = "";
    public int Nivel { get; set; } = 1;
    public string Subclasse { get; set; } = "";
}

public sealed class PerfilNome
{
    public string Nome { get; set; } = "";
}

/// <summary>Tudo o que fica em fichas.dados (JSON).</summary>
public sealed class FichaDados
{
    // Identidade
    public string Alias { get; set; } = "";
    public string Altura { get; set; } = "";
    public decimal PesoPersonagem { get; set; }
    public string Idade { get; set; } = "";
    public string Nascimento { get; set; } = "";
    public string Alinhamento { get; set; } = "";
    public string PassivaUnica { get; set; } = "";
    /// <summary>Link de uma imagem do personagem (Imgur, Discord, etc.)</summary>
    public string RetratoUrl { get; set; } = "";
    /// <summary>Que parte do retrato aparece no quadrado (posição e zoom)</summary>
    public RetratoEnquadre RetratoEnquadre { get; set; } = new();
    /// <summary>História do personagem (aparece no Cartão). Aceita Markdown.</summary>
    public string Historia { get; set; } = "";
    /// <summary>Cartão visível para qualquer pessoa com o link</summary>
    public bool CartaoPublico { get; set; }

    /// <summary>Classes do personagem (multiclasse). A primeira é a principal.</summary>
    public List<ClasseNivel> Classes { get; set; } = [];

    /// <summary>Subclasse da classe principal (mantido por compatibilidade)</summary>
    public string Subclasse { get; set; } = "";
    public string SubRaca { get; set; } = "";
    /// <summary>Atributo escolhido para o bônus da raça ("raca") e da sub-raça ("sub") quando há opção</summary>
    public Dictionary<string, List<string>> EscolhasRaciais { get; set; } = new();
    /// <summary>Bônus da raça já calculado (o servidor soma isto nas rolagens)</summary>
    public Dictionary<string, int> BonusRacial { get; set; } = new();

    // Feats e magias escolhidos (ids de wwwroot/data/skills.json)
    public List<string> Feats { get; set; } = [];
    public List<string> Magias { get; set; } = [];

    /// <summary>Habilidades criadas pelo próprio jogador durante as sessões.</summary>
    public List<HabilidadeUnica> HabilidadesUnicas { get; set; } = [];

    /// <summary>Ordem escolhida pelo jogador para as habilidades de classe, subclasse, raça e Cor (ids).</summary>
    public List<string> OrdemHabilidades { get; set; } = [];

    /// <summary>Habilidades marcadas com ★ para o Modo jogo (ids de skills ou de habilidades únicas).</summary>
    public List<string> Favoritas { get; set; } = [];

    /// <summary>P.D. gastos por habilidade (id → usos). Zera no descanso longo.</summary>
    public Dictionary<string, int> PdUsados { get; set; } = new();

    // Atributos BASE (os totais somam os equipamentos). Cada um começa em 1.
    public Dictionary<string, int> Atributos { get; set; } = Regras.Atributos.ToDictionary(a => a.Sigla, _ => 1);
    public int PontosExtras { get; set; }

    // Perícias em que o personagem é proficiente
    public List<string> Pericias { get; set; } = [];

    // Recursos (bônus / perdas, como na planilha)
    public int HpBonus { get; set; }
    public int HpDano { get; set; }
    public int SanidadeBonus { get; set; }
    public int SanidadePerda { get; set; }
    /// <summary>Sanidade gasta na Vontade Arcana; volta no descanso longo</summary>
    public int SanidadeVontade { get; set; }
    public int BarreiraBonus { get; set; }
    public int BarreiraDano { get; set; }

    /// <summary>Carteira em Korins (₭)</summary>
    public int Korins { get; set; }

    // Condições
    public int Exaustao { get; set; } = 6;
    public int Fome { get; set; } = 2;
    public int Sede { get; set; } = 4;
    public int Movimento { get; set; } = 10;
    public int Afinidade { get; set; }

    public Dictionary<string, Equipamento> Equipamentos { get; set; } = new();
    public List<ItemInventario> Inventario { get; set; } = [];
    public List<Contato> Contatos { get; set; } = [];
    public string Anotacoes { get; set; } = "";
    public List<Caderneta> Cadernetas { get; set; } = [];

    /// <summary>Garante que todos os atributos, slots e campos de bônus existem (para os formulários).</summary>
    public void Normalizar()
    {
        Atributos ??= new();
        foreach (var a in Regras.Atributos)
            Atributos.TryAdd(a.Sigla, 1);

        Pericias ??= [];
        Classes ??= [];
        Feats ??= [];
        Magias ??= [];
        HabilidadesUnicas ??= [];
        OrdemHabilidades ??= [];
        Favoritas ??= [];
        RetratoEnquadre ??= new();
        Cadernetas ??= [];
        foreach (var h in HabilidadesUnicas) h.Bonus ??= new();
        PdUsados ??= new();
        Subclasse ??= "";
        SubRaca ??= "";
        EscolhasRaciais ??= new();
        BonusRacial ??= new();
        Inventario ??= [];
        Contatos ??= [];
        Equipamentos ??= new();

        foreach (var slot in Regras.Slots)
        {
            if (!Equipamentos.TryGetValue(slot.Chave, out var eq) || eq is null)
                Equipamentos[slot.Chave] = eq = new Equipamento();
            eq.Bonus ??= new();
            foreach (var chave in Regras.TodasChavesBonus)
                eq.Bonus.TryAdd(chave, 0);
        }
    }
}

public sealed class Equipamento
{
    public string Nome { get; set; } = "";
    /// <summary>Só no espaço da armadura: é armadura pesada (afeta feats como Brutamontes)</summary>
    public bool Pesada { get; set; }
    public string Descricao { get; set; } = "";
    public Dictionary<string, int> Bonus { get; set; } = new();
    /// <summary>Só nas armas: dados de dano, ex.: "1d8", "2d6" ou "1d10+1d4"</summary>
    public string DadoDano { get; set; } = "";
    /// <summary>Só nas armas: dano bônus fixo somado aos dados</summary>
    public int DanoFixo { get; set; }

    /// <summary>Expressão de dano da arma (ex.: "1d8+3"), ou null se não tiver dados de dano.</summary>
    public string? ExpressaoDano()
    {
        var dado = (DadoDano ?? "").Replace(" ", "").ToLowerInvariant();
        if (dado.Length == 0 || !dado.Contains('d')) return null;
        return DanoFixo switch { > 0 => $"{dado}+{DanoFixo}", < 0 => $"{dado}{DanoFixo}", _ => dado };
    }
}

public sealed class ItemInventario
{
    public string Nome { get; set; } = "";
    public decimal Quantidade { get; set; } = 1;
    public decimal PesoUnitario { get; set; }
    public string Descricao { get; set; } = "";
    /// <summary>Comida do catálogo: valores na escala do catálogo (negativo = mata a fome/sede)</summary>
    public int? ComidaFome { get; set; }
    public int? ComidaSede { get; set; }

    private static readonly System.Text.RegularExpressions.Regex DescricaoComida =
        new(@"Fome\s*(-?\d+)\s*·\s*Sede\s*(-?\d+)");

    /// <summary>Valores de comida (também lê itens antigos pela descrição "Fome X · Sede Y").</summary>
    public (int Fome, int Sede)? Comida()
    {
        if (ComidaFome is not null || ComidaSede is not null) return (ComidaFome ?? 0, ComidaSede ?? 0);
        var m = DescricaoComida.Match(Descricao ?? "");
        return m.Success ? (int.Parse(m.Groups[1].Value), int.Parse(m.Groups[2].Value)) : null;
    }
}

public sealed class Contato
{
    public string Nome { get; set; } = "";
    public string Altura { get; set; } = "";
    public string Faccao { get; set; } = "";
    public string Observacoes { get; set; } = "";
    public string Quests { get; set; } = "";
}


/// <summary>Habilidade única do personagem (criada pelo jogador, com dado próprio).</summary>
public sealed class HabilidadeUnica
{
    public string Id { get; set; } = "unica-" + Guid.NewGuid().ToString("N")[..8];
    public string Nome { get; set; } = "";
    /// <summary>Ação Grande, Ação Bônus, Reação, Livre, Passiva</summary>
    public string Acao { get; set; } = "Ação Grande";
    public string Descricao { get; set; } = "";
    /// <summary>Dado de dano/efeito, ex.: "2d6", "1d8+3". Vazio = sem rolagem.</summary>
    public string Dado { get; set; } = "";
    /// <summary>Atributo somado ao dado (opcional)</summary>
    public string? Atributo { get; set; }
    /// <summary>Tem rolagem de acerto: 1d20 + atributo + proficiência</summary>
    public bool Acerto { get; set; }
    /// <summary>Usos por descanso longo (0 = sem limite)</summary>
    public int Pd { get; set; }
    /// <summary>Bônus passivos que a habilidade dá na ficha, ex.: {"FOR": 5}</summary>
    public Dictionary<string, int> Bonus { get; set; } = new();
}


/// <summary>Uma caderneta de anotações (ex.: uma investigação, uma planta estranha).</summary>
public class Caderneta
{
    public string Id { get; set; } = "cad-" + Guid.NewGuid().ToString("N")[..8];
    public string Nome { get; set; } = "";
    public string Categoria { get; set; } = "";
    public string Texto { get; set; } = "";
    public DateTime Criada { get; set; } = DateTime.UtcNow;
}

/// <summary>Enquadramento do retrato no quadrado: ponto de foco (0–100%) e zoom (100% = sem zoom).</summary>
public sealed class RetratoEnquadre
{
    public int X { get; set; } = 50;
    public int Y { get; set; } = 50;
    public int Zoom { get; set; } = 100;

    public string Estilo()
    {
        var x = Math.Clamp(X, 0, 100);
        var y = Math.Clamp(Y, 0, 100);
        var z = Math.Clamp(Zoom, 100, 400) / 100.0;
        var zt = z.ToString("0.##", System.Globalization.CultureInfo.InvariantCulture);
        return $"object-position:{x}% {y}%;transform-origin:{x}% {y}%;transform:scale({zt})";
    }
}
