// Ajudantes de interface do Gênesis (chamados pelo Blazor).
window.genesis = (function () {
    // ===== Arrastar para organizar =====
    // Qualquer elemento com data-arrastar="prefixo:chave" vira uma lista arrastável.
    // Cada componente só cuida das listas com o seu prefixo.
    // O DOM volta ao lugar depois de soltar: quem reordena de verdade é o Blazor.
    function varrer(dotnet, prefixo) {
        if (!window.Sortable) return;
        document.querySelectorAll('[data-arrastar^="' + prefixo + ':"]').forEach(function (el) {
            var ativo = el.getAttribute('data-arrastar-ativo') !== 'false';
            if (el._genesisSortable) {
                el._genesisSortable.option('disabled', !ativo);
                el._genesisDotnet = dotnet;
                return;
            }
            el._genesisDotnet = dotnet;
            el._genesisSortable = Sortable.create(el, {
                handle: '.alca-arrastar',
                animation: 160,
                disabled: !ativo,
                ghostClass: 'arrastando-fantasma',
                chosenClass: 'arrastando-escolhido',
                forceFallback: false,
                fallbackTolerance: 4,
                onStart: function (evt) {
                    evt.item._genesisProximo = evt.item.nextSibling;
                },
                onEnd: function (evt) {
                    // devolve o elemento ao lugar original antes do Blazor redesenhar
                    evt.from.insertBefore(evt.item, evt.item._genesisProximo || null);
                    if (evt.oldIndex === evt.newIndex) return;
                    var chave = el.getAttribute('data-arrastar');
                    if (el._genesisDotnet)
                        el._genesisDotnet.invokeMethodAsync('MoverArrastado', chave, evt.oldIndex, evt.newIndex);
                }
            });
        });
    }

    // ===== Som e aviso na aba =====
    var audio = null;
    function silenciado() {
        try { return localStorage.getItem('genesis.som') === '0'; } catch (e) { return false; }
    }
    function tocar(tipo) {
        if (silenciado()) return;
        try {
            audio = audio || new (window.AudioContext || window.webkitAudioContext)();
            if (audio.state === 'suspended') audio.resume();
            var notas = tipo === 'conquista' ? [523, 659, 784, 1047] : tipo === 'vez' ? [660, 880, 1100] : [880, 660];
            var t = audio.currentTime;
            notas.forEach(function (f, i) {
                var o = audio.createOscillator(), g = audio.createGain();
                o.type = 'sine';
                o.frequency.value = f;
                g.gain.setValueAtTime(0.0001, t + i * 0.13);
                g.gain.exponentialRampToValueAtTime(0.18, t + i * 0.13 + 0.02);
                g.gain.exponentialRampToValueAtTime(0.0001, t + i * 0.13 + 0.22);
                o.connect(g); g.connect(audio.destination);
                o.start(t + i * 0.13); o.stop(t + i * 0.13 + 0.25);
            });
        } catch (e) { }
    }

    var tituloOriginal = null, piscando = null;
    function piscarAba(texto) {
        if (piscando) clearInterval(piscando);
        tituloOriginal = tituloOriginal || document.title;
        var alterna = false;
        piscando = setInterval(function () {
            document.title = (alterna = !alterna) ? texto : tituloOriginal;
        }, 900);
        var parar = function () {
            if (document.hidden) return;
            clearInterval(piscando); piscando = null;
            document.title = tituloOriginal; tituloOriginal = null;
            document.removeEventListener('visibilitychange', parar);
            window.removeEventListener('focus', parar);
        };
        document.addEventListener('visibilitychange', parar);
        window.addEventListener('focus', parar);
        // se a pessoa já está olhando para a página, pisca só um pouco
        if (!document.hidden && document.hasFocus()) setTimeout(parar, 4000);
    }
    function avisar(tipo, texto) {
        tocar(tipo);
        piscarAba(texto);
    }

    // ===== Imagem do cartão (PNG) =====
    function carregarScript(src) {
        return new Promise(function (ok, falha) {
            var s = document.createElement('script');
            s.src = src; s.onload = ok; s.onerror = falha;
            document.head.appendChild(s);
        });
    }
    async function baixarImagem(seletor, nomeArquivo) {
        if (!window.htmlToImage) await carregarScript('js/html-to-image.js');
        var el = document.querySelector(seletor);
        if (!el) return 'Cartão não encontrado.';
        var opcoes = { pixelRatio: 2, backgroundColor: '#0f0d17' };
        var baixar = function (url) {
            var a = document.createElement('a');
            a.href = url; a.download = nomeArquivo; document.body.appendChild(a); a.click(); a.remove();
        };
        // 1) do jeito normal (retrato enviado pela ficha ou de site que libera cópia)
        try {
            baixar(await window.htmlToImage.toPng(el, opcoes));
            return null;
        } catch (e) { }

        // 2) retratos de sites que bloqueiam cópia (ex.: Pinterest): passa por um serviço público de imagens
        var imgs = Array.prototype.slice.call(el.querySelectorAll('img')).filter(function (i) {
            return /^https?:/i.test(i.src) && i.src.indexOf(location.origin) !== 0;
        });
        var originais = imgs.map(function (i) { return i.src; });
        try {
            await Promise.all(imgs.map(function (i) {
                return new Promise(function (ok) {
                    i.crossOrigin = 'anonymous';
                    i.onload = ok; i.onerror = ok;
                    i.src = 'https://images.weserv.nl/?url=' + encodeURIComponent(i.src);
                    setTimeout(ok, 8000);
                });
            }));
            baixar(await window.htmlToImage.toPng(el, opcoes));
            return null;
        } catch (e) {
        } finally {
            imgs.forEach(function (i, n) { i.removeAttribute('crossorigin'); i.src = originais[n]; });
        }

        // 3) sem o retrato
        try {
            opcoes.filter = function (n) { return !(n.tagName === 'IMG' && imgs.indexOf(n) >= 0); };
            baixar(await window.htmlToImage.toPng(el, opcoes));
            return 'Imagem baixada, mas sem o retrato: o site onde ele está não deixa copiar. Para o retrato sair na imagem, use o botão "Enviar imagem" no Retrato da ficha.';
        } catch (e) {
            return 'Não deu para gerar a imagem. Tente usar o botão "Enviar imagem" no Retrato da ficha.';
        }
    }
    async function copiar(texto) {
        try { await navigator.clipboard.writeText(texto); return true; } catch (e) { return false; }
    }

    return {
        varrer: varrer,
        baixarImagem: baixarImagem,
        copiar: copiar,
        // fecha os submenus do topo (abertos por foco) depois de escolher uma página
        soltarFoco: function () {
            var a = document.activeElement;
            if (a && a.closest && a.closest('.menu-grupo')) a.blur();
        },
        avisar: avisar,
        tocar: tocar,
        somLigado: function () { return !silenciado(); },
        definirSom: function (ligado) { try { localStorage.setItem('genesis.som', ligado ? '1' : '0'); } catch (e) { } }
    };
})();
