// =========================================================================================
// LOGISTICA - HORIZONTE DE STOCK
// =========================================================================================
(function () {
    'use strict';

    var $pag = $('#pagHorizonte');
    var urlDatos = $pag.data('url-datos');
    var urlExcel = $pag.data('url-excel');
    var datos = null;
    var semanas = 8, baseStock = 'ERP';

    function cargar() {
        Log.cargando('#contTabla', 'Calculando horizonte...');
        $.ajax({
            url: urlDatos,
            data: { semanas: semanas, baseStock: baseStock, cliente: $('#cboCliente').val() || '' },
            cache: false,
            dataType: 'json'
        }).done(function (res) {
            if (!res || !res.success) {
                $('#contTabla').html('<div class="log-vacio"><i class="fas fa-triangle-exclamation"></i> ' + Log.esc(Log.msgError(res)) + '</div>');
                return;
            }
            datos = res;
            llenarCombos();
            pintarKpis();
            pintarTabla();
            pintarNoEstimables();
        }).fail(function (xhr) {
            $('#contTabla').html('<div class="log-vacio"><i class="fas fa-triangle-exclamation"></i> No se pudo calcular el horizonte (HTTP ' + xhr.status + ').</div>');
        });
    }

    function llenarCombos() {
        var $cli = $('#cboCliente'), actual = $cli.val();
        $cli.find('option:not(:first)').remove();
        $.each(datos.Clientes || [], function (i, c) { $cli.append($('<option>').val(c).text(c)); });
        $cli.val(actual);

        var $fam = $('#cboFamilia'), famAct = $fam.val(), familias = {};
        $.each(datos.Insumos, function (i, x) { if (x.Familia) familias[x.Familia] = true; });
        $fam.find('option:not(:first)').remove();
        $.each(Object.keys(familias).sort(), function (i, f) { $fam.append($('<option>').val(f).text(f)); });
        $fam.val(famAct);
    }

    function pintarKpis() {
        $('#kpiComprar').text(datos.ComprarYa);
        $('#kpiPronto').text(datos.Pronto);
        $('#kpiMonto').text(Log.dinero(datos.MontoSugeridoUSD, 'USD'));
        $('#kpiNP').text(datos.NPsProyectadas + ' de ' + (datos.NPsProyectadas + datos.NPsNoEstimables));
        $('#kpiNPSub').html(Log.num(datos.PrendasProyectadas, 0) + ' prendas proyectadas · <b>' + datos.NPsNoEstimables + '</b> NP sin receta');
        $('#lblAntic').text(datos.AnticipacionDias + ' días');
        $('#lblCalculo').text('Calculado ' + datos.FechaCalculo + ' · stock ' + (datos.BaseStock === 'APP' ? 'del aplicativo' : 'del ERP') + ' · ' + datos.Semanas + ' semanas');
    }

    function filtrar() {
        var fam = $('#cboFamilia').val(), est = $('#cboEstado').val(), q = ($('#txtBuscar').val() || '').toLowerCase();
        return $.grep(datos.Insumos, function (x) {
            if (fam && x.Familia !== fam) return false;
            if (est === 'criticos' && x.Estado === 'Sin demanda') return false;
            if (est && est !== 'criticos' && x.Estado !== est) return false;
            if (q && (x.CodInsumo + ' ' + x.Descripcion).toLowerCase().indexOf(q) < 0) return false;
            return true;
        });
    }

    // Semana en que la demanda acumulada supera el stock base (-1 si no se agota)
    function semanaQuiebre(x) {
        var acum = 0, stock = Math.max(x.StockBase, 0);
        for (var w = 0; w < x.DemandaSemanas.length; w++) {
            acum += x.DemandaSemanas[w];
            if (x.DemandaSemanas[w] > 0 && acum > stock) return w;
        }
        return -1;
    }

    function pintarTabla() {
        var filas = filtrar();
        $('#lblConteo').text('(' + filas.length + ' de ' + datos.Insumos.length + ')');
        if (!filas.length) {
            $('#contTabla').html('<div class="log-vacio"><i class="fas fa-box-open"></i> No hay insumos con los filtros elegidos.</div>');
            return;
        }

        var h = '<table class="log-tabla"><thead><tr>' +
            '<th>Estado</th><th class="col-fija">Insumo</th>' +
            '<th class="num">Stock ERP</th><th class="num">Stock aplic.</th>';
        $.each(datos.EtiquetasSemanas, function (i, s) { h += '<th class="num">' + Log.esc(s) + '</th>'; });
        h += '<th class="num">Demanda total</th><th class="num">Cobertura</th><th>Se agota</th>' +
             '<th class="num" title="Demanda durante plazo de reposición + stock de seguridad">Punto pedido</th>' +
             '<th class="num">Sugerido</th><th class="num">Monto</th><th>Confianza</th></tr></thead><tbody>';

        $.each(filas, function (i, x) {
            var wq = semanaQuiebre(x);
            var unidad = x.UnidadNoKg ? ' <span class="aviso-unidad" title="Unidad del ERP distinta de KG: el stock no es comparable">(' + Log.esc(x.Unidad) + ')</span>' : '';
            h += '<tr class="fila-clic" data-cod="' + Log.esc(x.CodInsumo) + '">' +
                '<td>' + Log.badgeEstado(x.Estado) + '</td>' +
                '<td class="col-fija"><div class="cod">' + Log.esc(x.CodInsumo) + unidad + '</div><div class="desc">' + Log.esc(x.Descripcion) + '</div></td>' +
                '<td class="num' + (datos.BaseStock === 'ERP' ? ' destacado' : '') + '">' + Log.kg(x.StockERP) + '</td>' +
                '<td class="num' + (datos.BaseStock === 'APP' ? ' destacado' : '') + '">' + Log.kg(x.StockApp) + '</td>';
            $.each(x.DemandaSemanas, function (w, v) {
                h += '<td class="sem' + (v === 0 ? ' cero' : '') + (w === wq ? ' quiebre' : '') + '"' +
                     (w === wq ? ' title="En esta semana se agota el stock"' : '') + '>' + (v === 0 ? '·' : Log.kg(v)) + '</td>';
            });
            h += '<td class="num destacado">' + Log.kg(x.DemandaTotalKg) + '</td>' +
                '<td class="num">' + (x.CoberturaDias == null ? '–' : Log.num(x.CoberturaDias, 0) + ' d') + '</td>' +
                '<td>' + Log.esc(x.FechaQuiebre || '–') + '</td>' +
                '<td class="num">' + (x.DemandaTotalKg > 0 ? Log.kg(x.PuntoPedidoKg) : '–') + '</td>' +
                '<td class="num destacado">' + (x.SugeridoKg > 0 ? Log.kg(x.SugeridoKg) + ' kg' : '–') + '</td>' +
                '<td class="num">' + (x.MontoSugerido > 0 ? Log.dinero(x.MontoSugerido, x.Moneda) : '–') + '</td>' +
                '<td>' + (x.DemandaTotalKg > 0
                    ? '<span class="confianza ' + (x.PctConfianzaAlta >= 50 ? 'conf-alta">Alta' : 'conf-media">Media') + '</span> <small style="color:#64748b;">' + x.NPs + ' NP</small>'
                    : '') + '</td>' +
                '</tr>';
        });
        h += '</tbody></table>';
        $('#contTabla').html(h);
    }

    function pintarNoEstimables() {
        var lista = datos.NoEstimables || [];
        if (!lista.length) {
            $('#contNoEst').html('<div class="log-vacio">Todas las NP del horizonte tienen receta o fórmula.</div>');
            return;
        }
        // Resumen por cliente
        var porCli = {};
        $.each(lista, function (i, n) {
            if (!porCli[n.Cliente]) porCli[n.Cliente] = { np: 0, pr: 0 };
            porCli[n.Cliente].np++; porCli[n.Cliente].pr += n.Prendas;
        });
        var resumen = $.map(Object.keys(porCli), function (c) { return { c: c, np: porCli[c].np, pr: porCli[c].pr }; })
                       .sort(function (a, b) { return b.pr - a.pr; });

        var h = '<div style="padding:10px 16px; color:#475569; font-size:13px;">' +
                '<i class="fas fa-lightbulb" style="color:#f39c12;"></i> Muchas de estas NP pueden no llevar estampado. ' +
                'Si sí lo llevan, registrar su receta (Desarrollo) mejora la proyección.</div>' +
                '<div style="display:flex; flex-wrap:wrap; gap:16px; padding:0 16px 16px;">' +
                '<div style="flex:1 1 280px;"><table class="log-tabla"><thead><tr><th>Cliente</th><th class="num">NP</th><th class="num">Prendas</th></tr></thead><tbody>';
        $.each(resumen, function (i, r) { h += '<tr><td>' + Log.esc(r.c) + '</td><td class="num">' + r.np + '</td><td class="num">' + Log.num(r.pr, 0) + '</td></tr>'; });
        h += '</tbody></table></div><div class="log-tabla-wrap" style="flex:2 1 500px; max-height:400px;"><table class="log-tabla"><thead><tr>' +
             '<th>NP</th><th>Cliente</th><th>Estilo propio</th><th>Estilo cliente</th><th class="num">Prendas</th><th>Estampado aprox.</th><th>Despacho</th></tr></thead><tbody>';
        $.each(lista, function (i, n) {
            h += '<tr><td class="cod">' + Log.esc(n.NP) + '</td><td>' + Log.esc(n.Cliente) + '</td><td>' + Log.esc(n.EstiloPropio) + '</td><td>' + Log.esc(n.EstiloCliente) +
                 '</td><td class="num">' + Log.num(n.Prendas, 0) + '</td><td>' + Log.esc(n.FechaEstampado) + '</td><td>' + Log.esc(n.FechaDespacho) + '</td></tr>';
        });
        h += '</tbody></table></div></div>';
        $('#contNoEst').html(h);
    }

    function abrirDetalle(cod) {
        var x = $.grep(datos.Insumos, function (i) { return i.CodInsumo === cod; })[0];
        var filas = $.grep(datos.Detalle, function (d) { return d.CodInsumo === cod; });
        $('#mdlTitulo').html('<i class="fas fa-flask"></i> ' + Log.esc(cod) + ' · ' + Log.esc(x ? x.Descripcion : ''));

        var h = '';
        if (x) {
            h += '<div class="log-kpis" style="margin-bottom:12px;">' +
                 '<div class="log-kpi"><div class="k-tit">Estado</div><div style="margin-top:8px;">' + Log.badgeEstado(x.Estado) + '</div></div>' +
                 '<div class="log-kpi"><div class="k-tit">Stock base</div><div class="k-val" style="font-size:1.4rem;">' + Log.kg(x.StockBase) + ' kg</div><div class="k-sub">' + (datos.BaseStock === 'APP' ? 'aplicativo' : 'ERP') + '</div></div>' +
                 '<div class="log-kpi"><div class="k-tit">Demanda ' + datos.Semanas + ' sem.</div><div class="k-val" style="font-size:1.4rem;">' + Log.kg(x.DemandaTotalKg) + ' kg</div></div>' +
                 '<div class="log-kpi"><div class="k-tit">Reposición</div><div class="k-val" style="font-size:1.4rem;">' + x.LeadTimeDias + ' d</div><div class="k-sub">+ ' + x.StockSeguridadDias + ' d de seguridad' + (x.LoteMinimoKg > 0 ? ' · lote ' + Log.kg(x.LoteMinimoKg) + ' kg' : '') + '</div></div>' +
                 '<div class="log-kpi"><div class="k-tit">Sugerido</div><div class="k-val" style="font-size:1.4rem;">' + (x.SugeridoKg > 0 ? Log.kg(x.SugeridoKg) + ' kg' : '–') + '</div><div class="k-sub">' + (x.MontoSugerido > 0 ? Log.dinero(x.MontoSugerido, x.Moneda) : '') + '</div></div>' +
                 '</div>';
        }
        if (!filas.length) {
            h += '<div class="log-vacio">Este insumo no tiene demanda proyectada en el horizonte; se muestra por su stock.</div>';
        } else {
            h += '<table class="log-tabla"><thead><tr><th>Estampado aprox.</th><th>NP</th><th>Cliente</th><th>Estilo</th><th class="num">Prendas</th>' +
                 '<th class="num">g/prenda</th><th class="num">Ya consumido</th><th class="num">Kg proyectados</th><th>Confianza</th></tr></thead><tbody>';
            $.each(filas, function (i, d) {
                h += '<tr><td>' + Log.esc(d.FechaEstampado) + '</td><td class="cod">' + Log.esc(d.NP) + '</td><td>' + Log.esc(d.Cliente) + '</td>' +
                     '<td>' + Log.esc(d.EstiloPropio) + '<div class="desc">' + Log.esc(d.EstiloCliente) + '</div></td>' +
                     '<td class="num">' + Log.num(d.Prendas, 0) + '</td><td class="num">' + Log.num(d.GramosPorPrenda, 2) + '</td>' +
                     '<td class="num">' + (d.ConsumidoKg > 0 ? Log.kg(d.ConsumidoKg) + ' kg' : '–') + '</td>' +
                     '<td class="num destacado">' + Log.kg(d.Kg) + '</td>' +
                     '<td><span class="confianza ' + (d.Confianza === 'Alta' ? 'conf-alta' : 'conf-media') + '">' + Log.esc(d.Confianza) + '</span></td></tr>';
            });
            h += '</tbody></table>';
        }
        $('#mdlCuerpo').html(h);
        $('#mdlDetalle').modal('show');
    }

    // ---- Eventos ----
    $('#segSemanas').on('click', 'button', function () {
        $('#segSemanas button').removeClass('activo'); $(this).addClass('activo');
        semanas = parseInt($(this).data('v'), 10); cargar();
    });
    $('#segBase').on('click', 'button', function () {
        $('#segBase button').removeClass('activo'); $(this).addClass('activo');
        baseStock = $(this).data('v'); cargar();
    });
    $('#cboCliente').on('change', cargar);
    $('#btnCalcular').on('click', cargar);
    $('#cboFamilia, #cboEstado').on('change', function () { if (datos) pintarTabla(); });
    $('#txtBuscar').on('input', function () { if (datos) pintarTabla(); });
    $('.log-kpi[data-filtro]').on('click', function () {
        $('#cboEstado').val($(this).data('filtro'));
        if (datos) pintarTabla();
    });
    var noEstVisible = false;
    $('#kpiCobertura, #btnVerNoEst').on('click', function () {
        // Desde la tarjeta KPI siempre se abre; desde el botón alterna
        noEstVisible = this.id === 'kpiCobertura' ? true : !noEstVisible;
        if (noEstVisible) $('#contNoEst').slideDown(150); else $('#contNoEst').slideUp(150);
        $('#btnVerNoEst').html(noEstVisible ? '<i class="fas fa-eye-slash"></i> Ocultar' : '<i class="fas fa-eye"></i> Mostrar');
        if (this.id === 'kpiCobertura') $('html, body').animate({ scrollTop: $('#panelNoEstimables').offset().top - 20 }, 300);
    });
    $('#contTabla').on('click', 'tr.fila-clic', function () { abrirDetalle($(this).data('cod')); });
    $('#btnExcel').on('click', function () {
        window.location = urlExcel + '?semanas=' + semanas + '&baseStock=' + encodeURIComponent(baseStock) +
                          '&cliente=' + encodeURIComponent($('#cboCliente').val() || '');
    });

    cargar();
})();
