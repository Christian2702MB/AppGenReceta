// =========================================================================================
// LOGISTICA - RECETA VS FORMULA
// =========================================================================================
(function () {
    'use strict';

    var urlDatos = $('#pagRxF').data('url-datos');
    var datos = null, tab = 'ranking';

    var hoy = new Date();
    $('#txtHasta').val(Log.iso(hoy));
    $('#txtDesde').val(Log.iso(new Date(hoy.getFullYear(), hoy.getMonth() - 6, 1)));

    function cargar() {
        Log.cargando('#contTabla');
        $.ajax({ url: urlDatos, data: { desde: $('#txtDesde').val(), hasta: $('#txtHasta').val() }, cache: false, dataType: 'json' })
            .done(function (res) {
                if (!res || !res.success) {
                    $('#contTabla').html('<div class="log-vacio"><i class="fas fa-triangle-exclamation"></i> ' + Log.esc(Log.msgError(res)) + '</div>');
                    return;
                }
                datos = res;
                pintarKpis();
                pintarTab();
            })
            .fail(function (xhr) {
                $('#contTabla').html('<div class="log-vacio"><i class="fas fa-triangle-exclamation"></i> No se pudo consultar (HTTP ' + xhr.status + ').</div>');
            });
    }

    function pct(a, b) { return b > 0 ? Log.num(100 * a / b, 0) + '%' : '–'; }

    function pintarKpis() {
        $('#kpiFxR').text(pct(datos.FormulasConReceta, datos.TotalFormulas));
        $('#kpiFxRSub').text(datos.FormulasConReceta + ' de ' + datos.TotalFormulas + ' fórmulas del periodo');
        $('#kpiRxF').text(pct(datos.RecetasConFormula, datos.TotalRecetas));
        $('#kpiRxFSub').text(datos.RecetasConFormula + ' de ' + datos.TotalRecetas + ' recetas del periodo');
        var suma = 0, n = 0, camb = 0;
        $.each(datos.Detalle, function (i, d) {
            if (d.EnFormula && d.EnReceta) { suma += Math.abs(d.Desviacion); n++; } else camb++;
        });
        $('#kpiDesv').text(n ? Log.num(suma / n, 1) + ' pts' : '–');
        $('#kpiCamb').text(camb);
    }

    function pasaFiltro(d) {
        var est = $('#cboEstado').val(), q = ($('#txtBuscar').val() || '').toLowerCase();
        if (est === 'dif' && d.Estado === 'Similar') return false;
        if (est && est !== 'dif' && d.Estado !== est) return false;
        if (q && [d.NP, d.Cliente, d.Item, d.Combo, d.EstiloPropio, d.CodInsumo, d.Descripcion].join(' ').toLowerCase().indexOf(q) < 0) return false;
        return true;
    }

    function badge(estado) {
        var cls = { 'Similar': 'estado-ok', 'Ajustado': 'estado-pronto', 'Agregado en fórmula': 'estado-comprar', 'No usado en fórmula': 'estado-sin' }[estado] || 'estado-sin';
        return '<span class="estado ' + cls + '">' + Log.esc(estado) + '</span>';
    }

    function barraDesv(v) {
        // Barra centrada: izquierda = la fórmula usa menos que la receta, derecha = usa más
        var w = Math.min(Math.abs(v), 50) / 50 * 50;
        var color = Math.abs(v) <= 2 ? '#15803d' : (v > 0 ? '#b45309' : '#1e40af');
        var izq = v < 0 ? (50 - w) : 50;
        return '<div style="position:relative; height:10px; background:#f1f5f9; border-radius:4px; min-width:120px;">' +
               '<div style="position:absolute; left:50%; top:-2px; bottom:-2px; width:1px; background:#94a3b8;"></div>' +
               '<div style="position:absolute; left:' + izq + '%; width:' + w + '%; height:10px; background:' + color + '; border-radius:4px;"></div></div>';
    }

    function pintarTab() {
        if (!datos) return;
        if (!datos.Detalle.length) {
            $('#contTabla').html('<div class="log-vacio"><i class="fas fa-link-slash"></i> No hay fórmulas emparejadas con una receta en el periodo.</div>');
            return;
        }
        if (tab === 'ranking') pintarRanking(); else pintarDetalle();
    }

    function pintarRanking() {
        var q = ($('#txtBuscar').val() || '').toLowerCase();
        var lista = $.grep(datos.Ranking, function (r) { return !q || (r.CodInsumo + ' ' + r.Descripcion).toLowerCase().indexOf(q) >= 0; });
        var h = '<table class="log-tabla"><thead><tr><th>Insumo</th><th class="num">Fórmulas comparadas</th><th class="num">Desviación promedio</th>' +
                '<th class="num">Agregado en fórmula</th><th class="num">No usado en fórmula</th></tr></thead><tbody>';
        $.each(lista, function (i, r) {
            h += '<tr><td><div class="cod">' + Log.esc(r.CodInsumo) + '</div><div class="desc">' + Log.esc(r.Descripcion) + '</div></td>' +
                 '<td class="num">' + r.Pares + '</td><td class="num destacado">' + Log.num(r.DesviacionPromedio, 2) + ' pts</td>' +
                 '<td class="num">' + (r.AgregadoEnFormula || '–') + '</td><td class="num">' + (r.NoUsadoEnFormula || '–') + '</td></tr>';
        });
        $('#contTabla').html(h + '</tbody></table>');
    }

    function pintarDetalle() {
        var filas = $.grep(datos.Detalle, pasaFiltro);
        if (!filas.length) { $('#contTabla').html('<div class="log-vacio">Sin diferencias con los filtros elegidos.</div>'); return; }
        var h = '<table class="log-tabla"><thead><tr><th>Insumo</th><th class="num">% receta</th><th class="num">% fórmula</th>' +
                '<th class="num">Diferencia</th><th title="Izquierda: la fórmula usa menos · Derecha: usa más">Comparación</th><th>Estado</th></tr></thead><tbody>';
        var actual = null;
        $.each(filas, function (i, d) {
            if (d.IdFormula !== actual) {
                actual = d.IdFormula;
                h += '<tr><td colspan="6" style="background:#eff6ff; font-weight:700; color:#002D72;">' +
                     '<i class="fas fa-flask"></i> NP ' + Log.esc(d.NP) + ' · ' + Log.esc(d.Cliente) + ' · Item ' + Log.esc(d.Item) + ' · ' + Log.esc(d.Combo) +
                     ' <span style="font-weight:400; color:#475569;">— fórmula ' + d.IdFormula + ' (' + Log.esc(d.FechaCreacion) + ') vs receta ' + d.IdRecetas +
                     ' · emparejada por ' + Log.esc(d.Criterio) + (d.Tecnica ? ' · ' + Log.esc(d.Tecnica) : '') + '</span></td></tr>';
            }
            h += '<tr><td><div class="cod">' + Log.esc(d.CodInsumo) + '</div><div class="desc">' + Log.esc(d.Descripcion) + '</div></td>' +
                 '<td class="num">' + (d.EnReceta ? Log.num(d.PctReceta, 2) + '%' : '–') + '</td>' +
                 '<td class="num">' + (d.EnFormula ? Log.num(d.PctFormula, 2) + '%' : '–') + '</td>' +
                 '<td class="num destacado">' + (d.Desviacion > 0 ? '+' : '') + Log.num(d.Desviacion, 2) + '</td>' +
                 '<td>' + barraDesv(d.Desviacion) + '</td><td>' + badge(d.Estado) + '</td></tr>';
        });
        $('#contTabla').html(h + '</tbody></table>');
    }

    $('#tabs').on('click', 'button', function () {
        $('#tabs button').removeClass('activo'); $(this).addClass('activo');
        tab = $(this).data('tab'); pintarTab();
    });
    $('#btnCalcular').on('click', cargar);
    $('#cboEstado').on('change', pintarTab);
    $('#txtBuscar').on('input', pintarTab);

    cargar();
})();
