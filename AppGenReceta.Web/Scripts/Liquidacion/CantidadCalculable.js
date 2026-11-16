/* =========================================================================================
 * CantidadCalc: campo de cantidad que acepta sumas y restas (ej. 200+522+478 o 1500-120).
 *   - Solo números con punto decimal, "+" y "-". Sin eval(): parser propio.
 *   - Se calcula en milésimas (enteros) para evitar errores de coma flotante; máximo 3 decimales.
 *   - Enter o "=" resuelve la operación: el campo muestra el resultado y debajo queda
 *     "Calculado de: 200+522+478 · ↶ editar" para recuperarla.
 *   - CantidadCalc.valor() devuelve siempre el resultado; CantidadCalc.expresion() la operación
 *     escrita (o null si fue un número simple), para dejarla en el motivo del movimiento.
 * Requiere jQuery.
 * ========================================================================================= */
var CantidadCalc = (function ($) {
    'use strict';

    var NUMERO = /^(\d+(\.\d{1,3})?|\.\d{1,3})$/;

    /** Evalúa el texto. Devuelve { ok, vacio, valor, expresion, error }. */
    function evaluar(texto) {
        var t = (texto == null ? '' : String(texto)).replace(/\s+/g, '');
        if (!t) return { ok: false, vacio: true, valor: null, expresion: null, error: '' };

        if (!/^[0-9.+\-]+$/.test(t))
            return { ok: false, vacio: false, valor: null, expresion: null, error: 'Use solo números con + y -' };

        var partes = t.split(/([+\-])/);
        var total = 0, signo = 1;
        for (var i = 0; i < partes.length; i++) {
            var p = partes[i];
            if (i % 2 === 0) {
                if (!NUMERO.test(p))
                    return { ok: false, vacio: false, valor: null, expresion: null, error: 'Operación incompleta o no válida: use números con + y -' };
                total += signo * Math.round(parseFloat(p) * 1000);
            } else {
                signo = p === '-' ? -1 : 1;
            }
        }

        var valor = total / 1000;
        var expresion = partes.length > 1 ? partes.join('') : null;
        if (valor <= 0)
            return { ok: false, vacio: false, valor: valor, expresion: expresion, error: 'El resultado debe ser mayor a 0' };

        return { ok: true, vacio: false, valor: valor, expresion: expresion, error: '' };
    }

    function $de(el) { return el && el.jquery ? el : $(el); }

    /** Resultado numérico del campo (NaN si está vacío o es inválido). */
    function valor(el) {
        var r = evaluar($de(el).val());
        return r.ok ? r.valor : NaN;
    }

    /** Operación escrita (si el campo aún la tiene o si se resolvió con Enter); null si fue un número simple. */
    function expresion(el) {
        var $el = $de(el);
        var r = evaluar($el.val());
        if (r.expresion) return r.expresion;
        var guardada = $el.data('cc-expr');
        return (guardada && r.ok && r.valor === $el.data('cc-valor')) ? guardada : null;
    }

    /** Texto para el motivo: " [Cálculo: 200+522+478 = 1200 g]" o "" si no hubo operación. */
    function sufijoMotivo(el) {
        var e = expresion(el);
        if (!e) return '';
        if (e.length > 120) e = e.substring(0, 117) + '...';
        return ' [Cálculo: ' + e + ' = ' + formatear(valor(el)) + ' g]';
    }

    function formatear(n) {
        return (Math.round(n * 1000) / 1000).toString();
    }

    function lineaOrigen($el) {
        var $grupo = $el.closest('.input-group');
        var $linea = $grupo.siblings('.cc-origen');
        if (!$linea.length) {
            $linea = $('<small class="cc-origen" style="display:none;"></small>');
            $grupo.after($linea);
        }
        return $linea;
    }

    /** Quita la operación recordada (al abrir el modal o al escribir otro valor). */
    function limpiar(el) {
        $de(el).each(function () {
            var $el = $(this);
            $el.removeData('cc-expr').removeData('cc-valor');
            lineaOrigen($el).hide().empty();
        });
    }

    /** Resuelve la operación: deja el resultado en el campo y recuerda la operación. */
    function resolver($el) {
        var r = evaluar($el.val());
        if (!r.ok || !r.expresion) return;
        $el.data('cc-expr', r.expresion).data('cc-valor', r.valor);
        $el.val(formatear(r.valor));
        var $linea = lineaOrigen($el);
        $linea.empty()
            .append('<i class="fas fa-calculator"></i> Calculado de: ')
            .append($('<b></b>').text(r.expresion))
            .append(' · ')
            .append($('<a href="javascript:void(0)" class="cc-editar">↶ editar</a>'))
            .show();
        $el.trigger('input');
    }

    var TECLAS_LIBRES = ['Backspace', 'Delete', 'Tab', 'Escape', 'ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Home', 'End'];

    function init(selector) {
        $(document)
            .on('keydown', selector, function (e) {
                if (e.ctrlKey || e.metaKey || e.altKey || TECLAS_LIBRES.indexOf(e.key) > -1) return;
                if (e.key === 'Enter' || e.key === '=') {
                    e.preventDefault();
                    resolver($(this));
                    return;
                }
                if (e.key && e.key.length === 1 && !/[0-9.+\- ]/.test(e.key)) e.preventDefault();
            })
            .on('input', selector, function () {
                var $el = $(this);
                // Si el usuario cambia el resultado resuelto, se olvida la operación
                if ($el.data('cc-expr') && evaluar($el.val()).valor !== $el.data('cc-valor')) limpiar($el);
            })
            .on('click', '.cc-origen .cc-editar', function () {
                var $el = $(this).closest('.cc-origen').siblings('.input-group').find(selector);
                var expr = $el.data('cc-expr');
                limpiar($el);
                $el.val(expr).trigger('input').focus();
            })
            .on('show.bs.modal', '.modal', function () {
                limpiar($(this).find(selector));
            });

        if (!$('#cc-estilos').length) {
            $('<style id="cc-estilos">' +
                '.cc-origen{display:block;margin-top:4px;font-size:11.5px;color:#64748b;}' +
                '.cc-origen b{color:#334155;}' +
                '.cc-origen .cc-editar{color:#0d6efd;font-weight:600;text-decoration:none;}' +
                '.cc-resultado{font-size:14px;font-weight:800;}' +
              '</style>').appendTo('head');
        }
    }

    return {
        evaluar: evaluar,
        valor: valor,
        expresion: expresion,
        sufijoMotivo: sufijoMotivo,
        formatear: formatear,
        limpiar: limpiar,
        init: init
    };
})(jQuery);
