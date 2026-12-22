namespace Genesis.Web.Models;

/// <summary>Conquistas automáticas. As metas são as mesmas da função do banco conquistas_atingidas.</summary>
public sealed record Conquista(string Codigo, string Icone, string Nome, string Descricao, int Atual, int Meta, DateTimeOffset? ObtidaEm = null, bool Oculta = false)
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

    /// <summary>
    /// Conquistas ocultas: aparecem como "???" até alguém desbloquear.
    /// Automáticas: o site descobre sozinho (regras na função conquistas_atingidas do banco).
    /// Do Mestre: momentos de história, concedidos pelo Mestre no perfil do jogador (lista conquistas_do_mestre no banco).
    /// </summary>
    public sealed record Oculta(string Codigo, string Icone, string Nome, string Descricao, bool DoMestre);

    public static readonly Oculta[] Ocultas =
    [
        // automáticas
        new("oc_alem_do_limite", "🌌", "Além do Limite", "Desbloqueou o segredo do nível 25: passou do nível 20, que deveria ser o máximo", false),
        new("oc_trinca_divina", "✨", "Trinca Divina", "Tirou três 20 naturais seguidos", false),
        new("oc_trinca_maldita", "🕳", "Trinca Maldita", "Tirou três 1 naturais seguidos", false),
        new("oc_coruja", "🦉", "Coruja da Madrugada", "Rolou dados às 3 da manhã", false),
        new("oc_midas", "💰", "Mão de Midas", "Juntou 10.000 Korins em um personagem", false),
        new("oc_loucura", "🌀", "À Beira da Loucura", "Um personagem chegou à Sanidade 0", false),
        // dadas pelo Mestre
        new("oc_matador_chefes", "🐲", "Matador de Chefes", "Derrotou um Boss de Campanha", true),
        new("oc_fim_jornada", "🏁", "Fim de Jornada", "Zerou uma campanha", true),
        new("oc_campeao_cor", "🎨", "Campeão da Cor", "Se tornou o Campeão de uma Cor", true),
        new("oc_heroi_nacional", "🏅", "Herói Nacional", "Virou herói de uma nação", true),
        new("oc_vilao_nacional", "😈", "Vilão Nacional", "Virou o vilão de uma nação", true),
        new("oc_regicida", "🗡", "Regicida", "Derrubou um rei ou governante", true),
        new("oc_imortal", "⚰️", "Imortal", "Morreu e voltou à vida", true),
        new("oc_voltou_abismo", "🌑", "Voltou do Abismo", "Encarou o Abismo e voltou para contar", true),
        new("oc_viu_cerca", "🔭", "Além da Cerca", "Viu o que existe além da Cerca", true),
        new("oc_tocado_caos", "🌪", "Tocado pelo Caos", "Foi marcado pelo Caos", true),
        new("oc_traidor", "🐍", "Traidor", "Traiu o grupo (e todo mundo lembra)", true),
        new("oc_pacifista", "🕊", "Pacifista", "Terminou um arco inteiro sem matar ninguém", true),
        new("oc_lenda_viva", "🎻", "Lenda Viva", "Virou canção ou lenda em alguma cidade", true),
        new("oc_domador", "🐺", "Domador", "Conquistou uma criatura ou montaria lendária", true),
        new("oc_herdeiro", "🏰", "Herdeiro", "Reivindicou um trono, um título ou uma herança", true),
        new("oc_ultimo_de_pe", "🩸", "Último de Pé", "Foi o único do grupo que ficou de pé num combate", true),
        new("oc_pacto", "📜", "Pacto Proibido", "Fez um pacto com uma entidade proibida", true),
        new("oc_deus_ex", "⚡", "Deus Ex Machina", "Salvou a mesa no último segundo, quando tudo parecia perdido", true),
        new("oc_efeito_borboleta", "🦋", "Efeito Borboleta", "Mudou o destino de um NPC salvando ele", true),
    ];

    public static bool EhOculta(string codigo) => codigo.StartsWith("oc_");

    /// <summary>Ocultas que o jogador já desbloqueou.</summary>
    public static List<Conquista> OcultasObtidas(PerfilNumeros n)
    {
        var obtidas = n.Obtidas.ToDictionary(o => o.Codigo, o => o.ObtidaEm);
        return Ocultas.Where(o => obtidas.ContainsKey(o.Codigo))
            .Select(o => new Conquista(o.Codigo, o.Icone, o.Nome, o.Descricao, 1, 1, obtidas[o.Codigo], Oculta: true))
            .OrderBy(c => c.ObtidaEm).ToList();
    }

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
        if (d is not null) return (d.Icone, d.Nome, d.Descricao);
        var o = Ocultas.FirstOrDefault(x => x.Codigo == codigo);
        return o is null ? ("🏅", codigo, "") : (o.Icone, o.Nome, o.Descricao);
    }

    /// <summary>Moldura da foto conforme os MVPs.</summary>
    public static string Moldura(int mvps, bool mestre) =>
        mestre ? "moldura-rei" : mvps >= 10 ? "moldura-ouro" : mvps >= 5 ? "moldura-prata" : mvps >= 1 ? "moldura-bronze" : "";

    public static string NomeMoldura(int mvps, bool mestre) =>
        mestre ? "Moldura do Rei" : mvps >= 10 ? "Moldura de ouro (10+ MVPs)" : mvps >= 5 ? "Moldura de prata (5+ MVPs)" : mvps >= 1 ? "Moldura de bronze (1+ MVP)" : "";
}
