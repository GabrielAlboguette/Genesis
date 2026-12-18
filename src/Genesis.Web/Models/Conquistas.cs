namespace Genesis.Web.Models;

/// <summary>Conquistas automáticas. As metas são as mesmas da função do banco conquistas_atingidas.</summary>
public sealed record Conquista(string Codigo, string Icone, string Nome, string Descricao, int Atual, int Meta, DateTimeOffset? ObtidaEm = null)
{
    public bool Obtida => ObtidaEm is not null;
    public int Mostrar => Math.Min(Atual, Meta);
}

public static class Conquistas
{
    private sealed record Def(string Codigo, string Icone, string Nome, string Descricao, Func<PerfilNumeros, int> Valor, int Meta);

    private static readonly Def[] Todas =
    [
        new("primeira_rolagem", "🎲", "Primeira rolagem", "Rolou os dados pela primeira vez", n => n.Rolagens, 1),
        new("rolador", "🎰", "Rolador", "Fez 100 rolagens", n => n.Rolagens, 100),
        new("viciado", "🌀", "Viciado em dados", "Fez 1000 rolagens", n => n.Rolagens, 1000),
        new("vinte", "🎯", "Primeiro 20 natural", "Tirou um 20 natural", n => n.Vintes, 1),
        new("abencoado", "🌟", "Abençoado", "Tirou 10 vintes naturais", n => n.Vintes, 10),
        new("azarado", "💀", "Azarado", "Tirou um 1 natural", n => n.Uns, 1),
        new("amaldicoado", "☠️", "Amaldiçoado", "Tirou 10 uns naturais", n => n.Uns, 10),
        new("presente", "🗓", "Presente", "Jogou 5 sessões", n => n.Sessoes, 5),
        new("veterano", "🛡", "Veterano", "Jogou 10 sessões", n => n.Sessoes, 10),
        new("lenda", "🏰", "Lenda da mesa", "Jogou 50 sessões", n => n.Sessoes, 50),
        new("subiu", "⬆️", "Mais forte", "Subiu de nível pela primeira vez", n => n.NiveisSubidos, 1),
        new("aventureiro", "🗡", "Aventureiro", "Subiu 5 níveis", n => n.NiveisSubidos, 5),
        new("heroi", "⚔️", "Herói", "Subiu 10 níveis", n => n.NiveisSubidos, 10),
        new("lendario", "🐉", "Lendário", "Subiu 15 níveis", n => n.NiveisSubidos, 15),
        new("mil_faces", "🎭", "Mil faces", "Criou 3 personagens", n => n.Personagens, 3),
        new("mvp", "🏆", "MVP", "Foi o MVP de uma sessão", n => n.Mvps, 1),
        new("estrela", "🥇", "Estrela da mesa", "Foi MVP 5 vezes", n => n.Mvps, 5),
        new("condecorado", "👑", "Condecorado", "Recebeu um título do Mestre", n => n.Titulos, 1),
        new("querido", "👏", "Querido", "Recebeu 10 elogios", n => n.ElogiosRecebidos, 10),
        new("companheiro", "🤝", "Bom companheiro", "Elogiou colegas 10 vezes", n => n.ElogiosFeitos, 10),
        new("sociavel", "💬", "Sociável", "Deixou 10 comentários em perfis", n => n.ComentariosFeitos, 10),
        new("tagarela", "🗣", "Tagarela", "Mandou 200 mensagens no chat", n => n.Mensagens, 200),
    ];

    /// <summary>Todas as conquistas, com o progresso do jogador; "obtida" vem do que o banco guardou.</summary>
    public static List<Conquista> De(PerfilNumeros n)
    {
        var obtidas = n.Obtidas.ToDictionary(o => o.Codigo, o => o.ObtidaEm);
        return Todas.Select(d => new Conquista(d.Codigo, d.Icone, d.Nome, d.Descricao, d.Valor(n), d.Meta,
            obtidas.TryGetValue(d.Codigo, out var quando) ? quando : null)).ToList();
    }

    /// <summary>Nome e ícone pelo código (pop-up e linha do tempo).</summary>
    public static (string Icone, string Nome, string Descricao) Info(string codigo)
    {
        var d = Todas.FirstOrDefault(x => x.Codigo == codigo);
        return d is null ? ("🏅", codigo, "") : (d.Icone, d.Nome, d.Descricao);
    }

    /// <summary>Moldura da foto conforme os MVPs.</summary>
    public static string Moldura(int mvps, bool mestre) =>
        mestre ? "moldura-rei" : mvps >= 10 ? "moldura-ouro" : mvps >= 5 ? "moldura-prata" : mvps >= 1 ? "moldura-bronze" : "";

    public static string NomeMoldura(int mvps, bool mestre) =>
        mestre ? "Moldura do Rei" : mvps >= 10 ? "Moldura de ouro (10+ MVPs)" : mvps >= 5 ? "Moldura de prata (5+ MVPs)" : mvps >= 1 ? "Moldura de bronze (1+ MVP)" : "";
}
