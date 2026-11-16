/* =========================================================================================
 * GrupoNP: patrón visual único para grupos de NP (principal + secundarias).
 *   - Píldora "+N NP" junto a la NP principal; al pasar el mouse o hacer clic muestra el detalle.
 *   - Chips de solo lectura para cabeceras (Editar fórmula, Control Operativo).
 *   - Texto oculto con las NP secundarias para que los buscadores existentes las encuentren.
 * Grupo = [{ NP, EsPrincipal, Version, Prendas }]. Desde Razor se envía como cadena
 * "NP|Prendas|Version|P;NP|Prendas|Version|;..." (P = principal) en el atributo data-gnp.
 * Requiere jQuery y Bootstrap 3 (popover).
 * ========================================================================================= */
var GrupoNP = (function ($) {
    'use strict';

    function esc(v) {
        return $('<div>').text(v == null ? '' : String(v)).html();
    }

    // COD_VERSION del ERP: P = producción, M = muestra; otras letras se muestran tal cual
    function tipoVersion(v) {
        v = (v || '').trim();
        if (!v) return '';
        var p = v.charAt(0).toUpperCase();
        return p === 'P' ? 'Producción ' + v : p === 'M' ? 'Muestra ' + v : 'Versión ' + v;
    }

    function ordenar(grupo) {
        return (grupo || []).slice().sort(function (a, b) {
            if (!!a.EsPrincipal !== !!b.EsPrincipal) return a.EsPrincipal ? -1 : 1;
            return (b.Prendas || 0) - (a.Prendas || 0);
        });
    }

    function serializar(grupo) {
        return ordenar(grupo).map(function (g) {
            return [g.NP, g.Prendas || 0, g.Version || '', g.EsPrincipal ? 'P' : ''].join('|');
        }).join(';');
    }

    function parse(cadena) {
        if (!cadena) return [];
        return cadena.split(';').filter(Boolean).map(function (x) {
            var p = x.split('|');
            return { NP: p[0], Prendas: parseInt(p[1], 10) || 0, Version: p[2] || '', EsPrincipal: p[3] === 'P' };
        });
    }

    function secundarias(grupo) {
        return ordenar(grupo).filter(function (g) { return !g.EsPrincipal; });
    }

    function total(grupo) {
        return (grupo || []).reduce(function (s, g) { return s + (g.Prendas || 0); }, 0);
    }

    /** Píldora "+N NP" (vacía si no hay secundarias) + texto oculto para el buscador. */
    function pillHtml(grupo) {
        var sec = secundarias(grupo);
        if (!sec.length) return '';
        return '<span class="gnp-pill" tabindex="0" role="button" data-gnp="' + esc(serializar(grupo)) + '"' +
               ' aria-label="Ver ' + sec.length + ' NP secundarias">+' + sec.length + ' NP</span>' +
               '<span class="gnp-busqueda">' + esc(sec.map(function (g) { return g.NP; }).join(' ')) + '</span>';
    }

    /** Contenido del popover: tabla compacta NP · tipo · prendas, principal con estrella. */
    function detalleHtml(grupo) {
        var filas = ordenar(grupo).map(function (g) {
            return '<tr' + (g.EsPrincipal ? ' class="gnp-principal"' : '') + '>' +
                '<td>' + (g.EsPrincipal ? '<i class="fas fa-star"></i> ' : '') + esc(g.NP) + '</td>' +
                '<td>' + esc(tipoVersion(g.Version)) + '</td>' +
                '<td class="text-right">' + (g.Prendas || 0).toLocaleString('es-PE') + '</td></tr>';
        }).join('');
        return '<table class="gnp-tabla"><thead><tr><th>NP</th><th>Tipo</th><th class="text-right">Prendas</th></tr></thead>' +
               '<tbody>' + filas + '</tbody>' +
               '<tfoot><tr><td colspan="2">Total del grupo</td><td class="text-right">' + total(grupo).toLocaleString('es-PE') + '</td></tr></tfoot></table>';
    }

    /** Chips de solo lectura para cabeceras. */
    function chipsHtml(grupo) {
        if (!grupo || grupo.length < 2) return '';
        return ordenar(grupo).map(function (g) {
            return '<span class="gnp-chip' + (g.EsPrincipal ? ' gnp-chip-principal' : '') + '" title="' + esc(tipoVersion(g.Version)) + '">' +
                (g.EsPrincipal ? '<i class="fas fa-star"></i> ' : '') + esc(g.NP) +
                '<span class="gnp-chip-num">' + (g.Prendas || 0).toLocaleString('es-PE') + '</span></span>';
        }).join('') +
        '<span class="gnp-total">Total: <b>' + total(grupo).toLocaleString('es-PE') + '</b> prendas</span>';
    }

    /** Activa los popovers de las píldoras dentro de un contenedor (o de toda la página).
     *  Antes convierte los marcadores de Razor <span class="gnp-slot" data-gnp="..."> en píldoras. */
    function init(contexto) {
        $(contexto || document).find('.gnp-slot').each(function () {
            $(this).replaceWith(pillHtml(parse($(this).attr('data-gnp'))));
        });
        $(contexto || document).find('.gnp-pill').each(function () {
            var $p = $(this);
            if ($p.data('bs.popover')) return;
            $p.popover({
                html: true,
                // Bootstrap 3.4.1 elimina <table> del contenido; aquí el contenido ya va escapado con esc()
                sanitize: false,
                trigger: 'hover focus',
                placement: 'auto bottom',
                container: 'body',
                title: 'NP del grupo',
                content: function () { return detalleHtml(parse($p.attr('data-gnp'))); }
            });
        });
    }

    // Estilos del componente (una sola vez)
    $(function () {
        if ($('#gnp-estilos').length) return;
        $('<style id="gnp-estilos">' +
            '.gnp-pill{display:inline-block;margin-left:6px;padding:1px 8px;border-radius:10px;font-size:11px;font-weight:700;' +
            'line-height:18px;color:#002D72;background:#e8eef8;border:1px solid #c7d4ea;cursor:pointer;white-space:nowrap;vertical-align:middle;}' +
            '.gnp-pill:hover,.gnp-pill:focus{background:#002D72;color:#fff;outline:none;}' +
            '.gnp-busqueda{display:none;}' +
            '.gnp-tabla{font-size:12px;width:100%;min-width:230px;}' +
            '.gnp-tabla th{color:#64748b;font-weight:600;font-size:10.5px;text-transform:uppercase;padding:2px 6px;border-bottom:1px solid #e2e8f0;}' +
            '.gnp-tabla td{padding:3px 6px;color:#334155;}' +
            '.gnp-tabla .gnp-principal td{font-weight:700;color:#002D72;}' +
            '.gnp-tabla .fa-star{color:#f39c12;font-size:10px;}' +
            '.gnp-tabla tfoot td{border-top:1px solid #e2e8f0;font-weight:700;color:#0f172a;}' +
            '.gnp-chip{display:inline-flex;align-items:center;gap:6px;margin:2px 6px 2px 0;padding:2px 10px;border-radius:12px;' +
            'font-size:12px;font-weight:600;color:#475569;background:#f1f5f9;border:1px solid #e2e8f0;}' +
            '.gnp-chip-principal{color:#002D72;background:#e8eef8;border-color:#c7d4ea;}' +
            '.gnp-chip .fa-star{color:#f39c12;font-size:10px;}' +
            '.gnp-chip-num{font-weight:700;color:#0f172a;}' +
            '.gnp-total{display:inline-block;margin-left:4px;font-size:12px;color:#64748b;}' +
            '.popover .gnp-tabla{margin:0;}' +
          '</style>').appendTo('head');
    });

    return {
        tipoVersion: tipoVersion,
        parse: parse,
        serializar: serializar,
        pillHtml: pillHtml,
        chipsHtml: chipsHtml,
        detalleHtml: detalleHtml,
        total: total,
        init: init
    };
})(jQuery);
