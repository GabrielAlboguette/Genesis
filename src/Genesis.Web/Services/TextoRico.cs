using Markdig;
using Microsoft.AspNetCore.Components;

namespace Genesis.Web.Services;

/// <summary>
/// Transforma texto com Markdown (negrito, listas, tabelas, citações) em HTML.
/// HTML escrito à mão é ignorado, por segurança. Quebras de linha simples são mantidas,
/// então texto comum continua aparecendo do jeito que foi digitado.
/// </summary>
public static class TextoRico
{
    private static readonly MarkdownPipeline Pipeline = new MarkdownPipelineBuilder()
        .UseAdvancedExtensions()
        .UseSoftlineBreakAsHardlineBreak()
        .DisableHtml()
        .Build();

    public static MarkupString Html(string? texto) =>
        new(Markdown.ToHtml(texto ?? "", Pipeline));
}
