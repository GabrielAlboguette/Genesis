using System.Globalization;
using System.Text;

namespace Genesis.Web.Models;

/// <summary>Classe CSS do tema da ficha conforme a Cor do personagem (ex.: "Rosa Estelar" → "cor-rosa-estelar").</summary>
public static class CorTema
{
    public static string Classe(string? cor)
    {
        if (string.IsNullOrWhiteSpace(cor)) return "";
        var semAcento = new StringBuilder();
        foreach (var ch in cor.Trim().ToLowerInvariant().Normalize(NormalizationForm.FormD))
        {
            if (CharUnicodeInfo.GetUnicodeCategory(ch) == UnicodeCategory.NonSpacingMark) continue;
            semAcento.Append(char.IsLetterOrDigit(ch) ? ch : '-');
        }
        return "com-cor cor-" + semAcento.ToString().Trim('-');
    }
}
