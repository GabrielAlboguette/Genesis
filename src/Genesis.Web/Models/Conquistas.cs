namespace Genesis.Web.Models;

/// <summary>Conquistas automáticas: o site dá sozinho, olhando os números do jogador.</summary>
public sealed record Conquista(string Icone, string Nome, string Descricao, int Atual, int Meta)
{
    public bool Obtida => Atual >= Meta;
    public int Mostrar => Math.Min(Atual, Meta);
}

public static class Conquistas
{
    public static List<Conquista> De(PerfilNumeros n) =>
    [
        new("🎲", "Primeira rolagem", "Rolou os dados pela primeira vez", n.Rolagens, 1),
        new("🎰", "Rolador", "Fez 100 rolagens", n.Rolagens, 100),
        new("🌀", "Viciado em dados", "Fez 1000 rolagens", n.Rolagens, 1000),
        new("🎯", "Primeiro 20 natural", "Tirou um 20 natural", n.Vintes, 1),
        new("🌟", "Abençoado", "Tirou 10 vintes naturais", n.Vintes, 10),
        new("💀", "Azarado", "Tirou um 1 natural", n.Uns, 1),
        new("☠️", "Amaldiçoado", "Tirou 10 uns naturais", n.Uns, 10),
        new("🗓", "Presente", "Jogou 5 sessões", n.Sessoes, 5),
        new("🛡", "Veterano", "Jogou 10 sessões", n.Sessoes, 10),
        new("🏰", "Lenda da mesa", "Jogou 50 sessões", n.Sessoes, 50),
        new("⬆️", "Aventureiro", "Chegou ao nível 5", n.NivelMax, 5),
        new("⚔️", "Herói", "Chegou ao nível 10", n.NivelMax, 10),
        new("🐉", "Ascendido", "Chegou ao nível 20", n.NivelMax, 20),
        new("🎭", "Mil faces", "Teve 3 personagens", n.Personagens, 3),
        new("🏆", "MVP", "Foi o MVP de uma sessão", n.Mvps, 1),
        new("🥇", "Estrela da mesa", "Foi MVP 5 vezes", n.Mvps, 5),
        new("👑", "Condecorado", "Recebeu um título do Mestre", n.Titulos, 1),
        new("👏", "Querido", "Recebeu 10 elogios", n.ElogiosRecebidos, 10),
        new("🤝", "Bom companheiro", "Elogiou colegas 10 vezes", n.ElogiosFeitos, 10),
        new("💬", "Sociável", "Deixou 10 comentários em perfis", n.ComentariosFeitos, 10),
        new("🗣", "Tagarela", "Mandou 200 mensagens no chat", n.Mensagens, 200),
    ];

    /// <summary>Moldura da foto conforme os MVPs.</summary>
    public static string Moldura(int mvps, bool mestre) =>
        mestre ? "moldura-rei" : mvps >= 10 ? "moldura-ouro" : mvps >= 5 ? "moldura-prata" : mvps >= 1 ? "moldura-bronze" : "";

    public static string NomeMoldura(int mvps, bool mestre) =>
        mestre ? "Moldura do Rei" : mvps >= 10 ? "Moldura de ouro (10+ MVPs)" : mvps >= 5 ? "Moldura de prata (5+ MVPs)" : mvps >= 1 ? "Moldura de bronze (1+ MVP)" : "";
}
