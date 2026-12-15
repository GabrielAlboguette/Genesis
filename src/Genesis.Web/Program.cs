using Genesis.Web;
using Genesis.Web.Services;
using Microsoft.AspNetCore.Components.Web;
using Microsoft.AspNetCore.Components.WebAssembly.Hosting;
using Microsoft.JSInterop;

var builder = WebAssemblyHostBuilder.CreateDefault(args);
builder.RootComponents.Add<App>("#app");
builder.RootComponents.Add<HeadOutlet>("head::after");

var authUrl = builder.Configuration["Neon:AuthUrl"]
              ?? throw new InvalidOperationException("Neon:AuthUrl não configurado em wwwroot/appsettings.json");
var dataApiUrl = builder.Configuration["Neon:DataApiUrl"]
                 ?? throw new InvalidOperationException("Neon:DataApiUrl não configurado em wwwroot/appsettings.json");

// HttpClient para arquivos do próprio site (conteúdo do livro, JSON das skills...)
builder.Services.AddScoped(_ => new HttpClient { BaseAddress = new Uri(builder.HostEnvironment.BaseAddress) });

// Login e banco (um único cliente para a vida do app no navegador)
builder.Services.AddSingleton(sp => new AuthService(new HttpClient(), sp.GetRequiredService<IJSRuntime>(), authUrl));
builder.Services.AddSingleton(sp => new DataApi(new HttpClient(), sp.GetRequiredService<AuthService>(), dataApiUrl));
builder.Services.AddSingleton<PerfilService>();
builder.Services.AddSingleton<CatalogoService>();
builder.Services.AddSingleton<MesaService>();
builder.Services.AddScoped<SkillService>();
builder.Services.AddSingleton<DiscordService>();
builder.Services.AddSingleton<RetratoService>();
builder.Services.AddSingleton<Visibilidade>();

var host = builder.Build();
await host.Services.GetRequiredService<AuthService>().InicializarAsync();
await host.RunAsync();
