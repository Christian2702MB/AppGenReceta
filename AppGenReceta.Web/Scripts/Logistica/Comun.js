// =========================================================================================
// MODULO LOGISTICA - utilidades compartidas
// =========================================================================================
var Log = (function () {
    'use strict';

    function esc(s) {
        return $('<div>').text(s == null ? '' : String(s)).html();
    }

    // Número con separador de miles (formato Perú) y decimales fijos
    function num(v, dec) {
        if (v == null || v === '' || isNaN(v)) return '';
        dec = dec == null ? 2 : dec;
        return Number(v).toLocaleString('es-PE', { minimumFractionDigits: dec, maximumFractionDigits: dec });
    }

    function kg(v) { return num(v, 2); }

    function dinero(v, moneda) {
        if (v == null || isNaN(v)) return '';
        return (moneda === 'USD' ? 'US$ ' : (moneda ? moneda + ' ' : '')) + num(v, 2);
    }

    // Mensaje de error de una respuesta JSON (o texto de respaldo si no es JSON)
    function msgError(res) {
        if (res && typeof res === 'object' && res.message) return res.message;
        if (typeof res === 'string' && res.indexOf('<') >= 0) return 'Su sesión expiró. Recargue la página e inicie sesión nuevamente.';
        return 'El servidor no devolvió detalle del error. Recargue la página e intente nuevamente.';
    }

    function claseEstado(estado) {
        switch (estado) {
            case 'Comprar ya': return 'estado-comprar';
            case 'Pronto': return 'estado-pronto';
            case 'OK': return 'estado-ok';
            default: return 'estado-sin';
        }
    }

    function iconoEstado(estado) {
        switch (estado) {
            case 'Comprar ya': return 'fa-circle-exclamation';
            case 'Pronto': return 'fa-clock';
            case 'OK': return 'fa-circle-check';
            default: return 'fa-minus';
        }
    }

    function badgeEstado(estado) {
        return '<span class="estado ' + claseEstado(estado) + '"><i class="fas ' + iconoEstado(estado) + '"></i> ' + esc(estado) + '</span>';
    }

    // Fecha yyyy-MM-dd para inputs type=date
    function iso(d) {
        var m = d.getMonth() + 1, dd = d.getDate();
        return d.getFullYear() + '-' + (m < 10 ? '0' : '') + m + '-' + (dd < 10 ? '0' : '') + dd;
    }

    function cargando(sel, texto) {
        $(sel).html('<div class="log-cargando"><i class="fas fa-spinner fa-spin"></i> ' + esc(texto || 'Cargando...') + '</div>');
    }

    return { esc: esc, num: num, kg: kg, dinero: dinero, msgError: msgError, badgeEstado: badgeEstado, iso: iso, cargando: cargando };
})();
