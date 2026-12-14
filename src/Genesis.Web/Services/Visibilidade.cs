using Microsoft.JSInterop;

namespace Genesis.Web.Services;

/// <summary>
/// Diz se a aba do site está à vista. As páginas que se atualizam sozinhas
/// param de consultar o banco quando a aba está escondida: isso deixa o
/// Neon "dormir" e economiza as horas de computação do plano gratuito.
/// </summary>
public sealed class Visibilidade(IJSRuntime js)
{
    public async Task<bool> VisivelAsync()
    {
        try
        {
            return await js.InvokeAsync<bool>("eval", "!document.hidden");
        }
        catch
        {
            return true;
        }
    }
}
