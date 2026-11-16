// =========================================================================================
// LOGISTICA - CONSUMO REAL
// =========================================================================================
(function () {
    'use strict';

    var $pag = $('#pagConsumo');
    var urlDatos = $pag.data('url-datos');
    var urlExcel = $pag.data('url-excel');
    var datos = null, grafico = null, tab = 'insumo';

    var hoy = new Date();
    $('#txtHasta').val(Log.iso(hoy));
    $('#txtDesde').val(Log.iso(new Date(hoy.getFullYear(), hoy.getMonth() - 5, 1)));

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
                pintarGrafico();
                pintarTab();
            })
            .fail(function (xhr) {
                $('#contTabla').html('<div class="log-vacio"><i class="fas fa-triangle-exclamation"></i> No se pudo consultar (HTTP ' + xhr.status + ').</div>');
            });
    }

    function meses() {
        var m = {};
        $.each(datos.PorMes, function (i, x) { m[x.Mes] = true; });
        return Object.keys(m).sort();
    }

    function pintarKpis() {
        var prod = 0, des = 0, monto = 0, porIns = {};
        $.each(datos.PorMes, function (i, x) {
            prod += x.KgProduccion; des += x.KgDesarrollo; if (x.Moneda === 'USD') monto += x.Monto;
            porIns[x.CodInsumo] = (porIns[x.CodInsumo] || 0) + x.Monto;
        });
        var top = Object.keys(porIns).sort(function (a, b) { return porIns[b] - porIns[a]; })[0];
        $('#kpiProd').text(Log.kg(prod));
        $('#kpiDes').text(Log.kg(des));
        $('#kpiMonto').text(Log.dinero(monto, 'USD'));
        $('#kpiIns').text(Object.keys(porIns).length);
        $('#kpiTop').text(top ? 'mayor monto: ' + top : '–');
    }

    function pintarGrafico() {
        var ms = meses(), kgP = [], kgD = [], monto = [];
        $.each(ms, function (i, m) {
            var p = 0, d = 0, mo = 0;
            $.each(datos.PorMes, function (j, x) { if (x.Mes === m) { p += x.KgProduccion; d += x.KgDesarrollo; if (x.Moneda === 'USD') mo += x.Monto; } });
            kgP.push(+p.toFixed(2)); kgD.push(+d.toFixed(2)); monto.push(+mo.toFixed(2));
        });
        if (grafico) grafico.destroy();
        if (typeof Chart === 'undefined') { $('#grfMeses').replaceWith('<div class="log-vacio">No se pudo cargar la librería de gráficos.</div>'); return; }
        grafico = new Chart(document.getElementById('grfMeses').getContext('2d'), {
            type: 'bar',
            data: {
                labels: ms,
                datasets: [
                    { label: 'Kg producción', data: kgP, backgroundColor: '#002D72', stack: 'kg', yAxisID: 'kg' },
                    { label: 'Kg desarrollo', data: kgD, backgroundColor: '#94a3b8', stack: 'kg', yAxisID: 'kg' },
                    { label: 'Monto US$', data: monto, type: 'line', borderColor: '#f39c12', backgroundColor: 'transparent', borderWidth: 3, yAxisID: 'monto', lineTension: 0.2 }
                ]
            },
            options: {
                maintainAspectRatio: false,
                tooltips: { mode: 'index', intersect: false, callbacks: { label: function (t, d) { return d.datasets[t.datasetIndex].label + ': ' + Log.num(t.yLabel, 2); } } },
                scales: {
                    xAxes: [{ stacked: true }],
                    yAxes: [
                        { id: 'kg', stacked: true, position: 'left', scaleLabel: { display: true, labelString: 'kg' }, ticks: { beginAtZero: true } },
                        { id: 'monto', position: 'right', gridLines: { drawOnChartArea: false }, scaleLabel: { display: true, labelString: 'US$' }, ticks: { beginAtZero: true } }
                    ]
                }
            }
        });
    }

    function pintarTab() {
        if (!datos) return;
        if (tab === 'insumo') return pintarInsumos();
        pintarGramos(tab === 'tecnica' ? datos.PorTecnica : datos.PorCliente, tab === 'tecnica' ? 'Técnica' : 'Cliente');
    }

    function pintarInsumos() {
        var ms = meses(), q = ($('#txtBuscar').val() || '').toLowerCase(), ins = {};
        $.each(datos.PorMes, function (i, x) {
            if (q && (x.CodInsumo + ' ' + x.Descripcion).toLowerCase().indexOf(q) < 0) return;
            if (!ins[x.CodInsumo]) ins[x.CodInsumo] = { cod: x.CodInsumo, desc: x.Descripcion, mon: x.Moneda, precio: x.PrecioUltCompra, mes: {}, kg: 0, monto: 0 };
            var k = x.KgProduccion + x.KgDesarrollo;
            ins[x.CodInsumo].mes[x.Mes] = (ins[x.CodInsumo].mes[x.Mes] || 0) + k;
            ins[x.CodInsumo].kg += k; ins[x.CodInsumo].monto += x.Monto;
        });
        var lista = $.map(ins, function (v) { return v; }).sort(function (a, b) { return b.monto - a.monto; });
        if (!lista.length) { $('#contTabla').html('<div class="log-vacio">Sin consumos en el periodo.</div>'); return; }

        var h = '<table class="log-tabla"><thead><tr><th class="col-fija">Insumo</th>';
        $.each(ms, function (i, m) { h += '<th class="num">' + Log.esc(m) + '</th>'; });
        h += '<th class="num">Total kg</th><th class="num">Precio</th><th class="num">Monto</th><th class="num">% monto</th></tr></thead><tbody>';
        var totMonto = 0; $.each(lista, function (i, x) { totMonto += x.monto; });
        $.each(lista, function (i, x) {
            h += '<tr><td class="col-fija"><div class="cod">' + Log.esc(x.cod) + '</div><div class="desc">' + Log.esc(x.desc) + '</div></td>';
            $.each(ms, function (j, m) { var v = x.mes[m] || 0; h += '<td class="sem' + (v === 0 ? ' cero' : '') + '">' + (v === 0 ? '·' : Log.kg(v)) + '</td>'; });
            h += '<td class="num destacado">' + Log.kg(x.kg) + '</td><td class="num">' + Log.dinero(x.precio, x.mon) + '</td>' +
                 '<td class="num destacado">' + Log.dinero(x.monto, x.mon) + '</td>' +
                 '<td class="num">' + (totMonto > 0 ? Log.num(100 * x.monto / totMonto, 1) + '%' : '') + '</td></tr>';
        });
        $('#contTabla').html(h + '</tbody></table>');
    }

    function pintarGramos(lista, titulo) {
        if (!lista || !lista.length) { $('#contTabla').html('<div class="log-vacio">Sin fórmulas terminadas con consumos en el periodo.</div>'); return; }
        var max = 0; $.each(lista, function (i, g) { if (g.GramosPorPrenda > max) max = g.GramosPorPrenda; });
        var h = '<table class="log-tabla"><thead><tr><th>' + titulo + '</th><th class="num">Fórmulas</th><th class="num">Prendas</th><th class="num">Kg</th><th class="num">g / prenda</th><th style="width:30%;"></th></tr></thead><tbody>';
        $.each(lista, function (i, g) {
            var pct = max > 0 ? Math.round(100 * g.GramosPorPrenda / max) : 0;
            h += '<tr><td class="cod">' + Log.esc(g.Grupo || '(sin dato)') + '</td><td class="num">' + g.Formulas + '</td><td class="num">' + Log.num(g.Prendas, 0) + '</td>' +
                 '<td class="num">' + Log.kg(g.Kg) + '</td><td class="num destacado">' + Log.num(g.GramosPorPrenda, 2) + '</td>' +
                 '<td><div style="background:#e2e8f0; border-radius:4px; height:10px;"><div style="width:' + pct + '%; background:#002D72; height:10px; border-radius:4px;"></div></div></td></tr>';
        });
        $('#contTabla').html(h + '</tbody></table>' +
            '<div style="padding:10px 16px; color:#64748b; font-size:12.5px;"><i class="fas fa-circle-info"></i> Con pocas fórmulas el promedio es poco representativo.</div>');
    }

    $('#tabs').on('click', 'button', function () {
        $('#tabs button').removeClass('activo'); $(this).addClass('activo');
        tab = $(this).data('tab'); pintarTab();
    });
    $('#btnCalcular').on('click', cargar);
    $('#txtBuscar').on('input', function () { if (tab === 'insumo') pintarTab(); });
    $('#btnExcel').on('click', function () {
        window.location = urlExcel + '?desde=' + $('#txtDesde').val() + '&hasta=' + $('#txtHasta').val();
    });

    cargar();
})();
