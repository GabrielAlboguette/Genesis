namespace Genesis.Web.Models;

/// <summary>Item à venda (wwwroot/data/loja.json, gerado por tools/extrair_loja.py).</summary>
public sealed class ItemLoja
{
    public string Id { get; set; } = "";
    public string Nome { get; set; } = "";
    public string Categoria { get; set; } = "";
    public string Descricao { get; set; } = "";
    public int Preco { get; set; }
    public string? Raridade { get; set; }
}
