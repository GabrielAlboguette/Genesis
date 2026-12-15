namespace Genesis.Web.Models;

/// <summary>Linha de "mensagens" (chat da mesa).</summary>
public sealed class Mensagem
{
    public long Id { get; set; }
    public string UserId { get; set; } = "";
    public Guid? FichaId { get; set; }
    public string Autor { get; set; } = "";
    public string Tipo { get; set; } = "texto";
    public string Texto { get; set; } = "";
    public string? ParaUserId { get; set; }
    public string? ParaNome { get; set; }
    public bool ParaGm { get; set; }
    public bool SomenteGm { get; set; }
    public RolagemChat? Rolagem { get; set; }
    public string? Imagem { get; set; }
    public DateTimeOffset CriadoEm { get; set; }
    public Guid? MesaId { get; set; }

    public bool Sussurro => ParaGm || ParaUserId is not null;
}

public sealed class RolagemChat
{
    public string Expressao { get; set; } = "";
    public string Detalhe { get; set; } = "";
    public long Total { get; set; }
    public int? Natural { get; set; }
    public string? Modo { get; set; }
}

/// <summary>Separa "/r 1d20 + 5 ataque" em expressão ("1d20+5") e rótulo ("ataque").</summary>
public static class ComandoChat
{
    public static (string Expressao, string Rotulo) Separar(string resto)
    {
        resto = resto.Trim();
        var i = 0;
        var ultimoValido = 0;
        while (i < resto.Length && "0123456789dD+-*/() ".Contains(resto[i]))
        {
            if (resto[i] != ' ') ultimoValido = i + 1;
            i++;
        }
        // "1d20 dano" — o "d" de "dano" não pode entrar na expressão
        while (ultimoValido > 0 && char.IsLetter(resto[ultimoValido - 1]) &&
               ultimoValido < resto.Length && char.IsLetter(resto[ultimoValido]))
        {
            ultimoValido--;
        }
        return (resto[..ultimoValido].Replace(" ", ""), resto[ultimoValido..].Trim());
    }
}
