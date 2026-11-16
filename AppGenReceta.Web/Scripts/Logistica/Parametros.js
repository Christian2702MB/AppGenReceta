// =========================================================================================
// LOGISTICA - PARAMETROS DE REPOSICION
// =========================================================================================
(function () {
    'use strict';

    var $pag = $('#pagParam');
    var urlDatos = $pag.data('url-datos');
    var urlGuardarInsumo = $pag.data('url-guardar-insumo');
    var urlGuardarGeneral = $pag.data('url-guardar-general');
    var generales = [], insumos = [], valGen = {};

    var etiquetas = {
        LeadTimeDias: { t: 'Plazo de reposición', u: 'días', i: 'fa-truck' },
        StockSeguridadDias: { t: 'Stock de seguridad', u: 'días de consumo', i: 'fa-shield-halved' },
        AnticipacionEstampadoDias: { t: 'Anticipación de estampado', u: 'días antes del despacho', i: 'fa-calendar-days' },
        GramosPrendaDefecto: { t: 'g/prenda por defecto', u: 'gramos (técnica sin historial)', i: 'fa-shirt' },
        AlmacenesERP: { t: 'Almacenes del ERP', u: 'códigos separados por coma', i: 'fa-warehouse' }
    };

    function toast(icono, texto) {
        Swal.fire({ toast: true, position: 'top-end', icon: icono, title: texto, showConfirmButton: false, timer: 2500 });
    }

    function cargar() {
        $.ajax({ url: urlDatos, cache: false, dataType: 'json' }).done(function (res) {
            if (!res || !res.success) {
                $('#contGenerales, #contTabla').html('<div class="log-vacio"><i class="fas fa-triangle-exclamation"></i> ' + Log.esc(Log.msgError(res)) + '</div>');
                return;
            }
            generales = res.generales || [];
            insumos = res.insumos || [];
            valGen = {};
            $.each(generales, function (i, g) { valGen[g.Clave] = g.Valor; });
            pintarGenerales();
            llenarFamilias();
            pintarInsumos();
        }).fail(function (xhr) {
            $('#contGenerales, #contTabla').html('<div class="log-vacio">No se pudo cargar (HTTP ' + xhr.status + ').</div>');
        });
    }

    function pintarGenerales() {
        var h = '<div class="log-kpis" style="margin:0;">';
        $.each(generales, function (i, g) {
            var e = etiquetas[g.Clave] || { t: g.Clave, u: '', i: 'fa-gear' };
            h += '<div class="log-kpi" style="min-width:230px;">' +
                 '<div class="k-tit"><i class="fas ' + e.i + '"></i> ' + Log.esc(e.t) + '</div>' +
                 '<div style="display:flex; gap:6px; margin-top:8px;">' +
                 '<input type="text" class="form-control input-gen" data-clave="' + Log.esc(g.Clave) + '" value="' + Log.esc(g.Valor) + '" style="max-width:120px; text-align:right;" />' +
                 '<button type="button" class="btn btn-log btn-log-primario btn-sm btn-guardar-gen" data-clave="' + Log.esc(g.Clave) + '" title="Guardar"><i class="fas fa-floppy-disk"></i></button></div>' +
                 '<div class="k-sub" style="margin-top:6px;">' + Log.esc(e.u) + '</div>' +
                 '<div class="k-sub" title="' + Log.esc(g.Descripcion) + '" style="font-size:11px;">' + (g.Usuario ? 'Modificado por ' + Log.esc(g.Usuario) + ' · ' + Log.esc(g.FechaActualizacion) : '') + '</div>' +
                 '</div>';
        });
        $('#contGenerales').html(h + '</div>');
    }

    function llenarFamilias() {
        var f = {}, $c = $('#cboFamilia');
        $.each(insumos, function (i, x) { if (x.Familia) f[x.Familia] = true; });
        $c.find('option:not(:first)').remove();
        $.each(Object.keys(f).sort(), function (i, v) { $c.append($('<option>').val(v).text(v)); });
    }

    function valor(v) { return v == null ? '' : v; }

    function pintarInsumos() {
        var q = ($('#txtBuscar').val() || '').toLowerCase(), fam = $('#cboFamilia').val(), ver = $('#cboVer').val();
        var filas = $.grep(insumos, function (x) {
            if (q && (x.CodInsumo + ' ' + x.Descripcion).toLowerCase().indexOf(q) < 0) return false;
            if (fam && x.Familia !== fam) return false;
            if (ver === 'propios' && x.LeadTimeDias == null && x.StockSeguridadDias == null && x.LoteMinimoKg == null) return false;
            if (ver === 'excluidos' && x.Activo) return false;
            return true;
        });
        $('#lblConteo').text('(' + filas.length + ' de ' + insumos.length + ')');
        if (!filas.length) { $('#contTabla').html('<div class="log-vacio">Sin insumos con los filtros elegidos.</div>'); return; }

        var h = '<table class="log-tabla"><thead><tr><th>Insumo</th><th>Unidad</th><th>Familia</th>' +
                '<th class="num">Plazo reposición (días)</th><th class="num">Stock seguridad (días)</th><th class="num">Lote mínimo (kg)</th>' +
                '<th>Incluir</th><th>Última modificación</th><th></th></tr></thead><tbody>';
        $.each(filas, function (i, x) {
            h += '<tr data-cod="' + Log.esc(x.CodInsumo) + '">' +
                 '<td><div class="cod">' + Log.esc(x.CodInsumo) + '</div><div class="desc">' + Log.esc(x.Descripcion) + '</div></td>' +
                 '<td>' + Log.esc(x.Unidad) + '</td><td>' + Log.esc(x.Familia) + '</td>' +
                 '<td class="num"><input type="number" min="0" max="365" step="1" class="input-param in-lt" value="' + valor(x.LeadTimeDias) + '" placeholder="' + Log.esc(valGen.LeadTimeDias || '') + '" /></td>' +
                 '<td class="num"><input type="number" min="0" max="365" step="1" class="input-param in-ss" value="' + valor(x.StockSeguridadDias) + '" placeholder="' + Log.esc(valGen.StockSeguridadDias || '') + '" /></td>' +
                 '<td class="num"><input type="number" min="0" step="0.5" class="input-param in-lote" value="' + valor(x.LoteMinimoKg) + '" placeholder="–" /></td>' +
                 '<td><input type="checkbox" class="in-activo"' + (x.Activo ? ' checked' : '') + ' /></td>' +
                 '<td><small style="color:#64748b;">' + (x.Usuario ? Log.esc(x.Usuario) + '<br>' + Log.esc(x.FechaActualizacion) : '–') + '</small></td>' +
                 '<td><button type="button" class="btn btn-log btn-sm btn-guardar" disabled title="Guardar cambios"><i class="fas fa-floppy-disk"></i> Guardar</button></td>' +
                 '</tr>';
        });
        $('#contTabla').html(h + '</tbody></table>');
    }

    function entero(v) { v = $.trim(v); return v === '' ? null : v; }

    // ---- Eventos ----
    $('#contTabla').on('input change', 'input', function () {
        var $tr = $(this).closest('tr');
        $tr.addClass('fila-modificada').find('.btn-guardar').prop('disabled', false).addClass('btn-log-primario');
    });

    $('#contTabla').on('click', '.btn-guardar', function () {
        var $tr = $(this).closest('tr'), $btn = $(this), cod = $tr.data('cod');
        var datos = {
            codInsumo: cod,
            leadTimeDias: entero($tr.find('.in-lt').val()),
            stockSeguridadDias: entero($tr.find('.in-ss').val()),
            loteMinimoKg: $.trim($tr.find('.in-lote').val()),
            activo: $tr.find('.in-activo').is(':checked')
        };
        if (datos.leadTimeDias === null) delete datos.leadTimeDias;
        if (datos.stockSeguridadDias === null) delete datos.stockSeguridadDias;
        $btn.prop('disabled', true).html('<i class="fas fa-spinner fa-spin"></i>');
        $.post(urlGuardarInsumo, datos, function (res) {
            if (res && res.success) {
                toast('success', res.message);
                var x = $.grep(insumos, function (i) { return i.CodInsumo === cod; })[0];
                if (x) {
                    x.LeadTimeDias = datos.leadTimeDias == null ? null : parseInt(datos.leadTimeDias, 10);
                    x.StockSeguridadDias = datos.stockSeguridadDias == null ? null : parseInt(datos.stockSeguridadDias, 10);
                    x.LoteMinimoKg = datos.loteMinimoKg === '' ? null : parseFloat(datos.loteMinimoKg);
                    x.Activo = datos.activo;
                }
                $tr.removeClass('fila-modificada');
                $btn.html('<i class="fas fa-check"></i> Guardado').removeClass('btn-log-primario');
            } else {
                Swal.fire('No se pudo guardar', Log.msgError(res), 'error');
                $btn.prop('disabled', false).html('<i class="fas fa-floppy-disk"></i> Guardar');
            }
        }).fail(function () {
            Swal.fire('Error', 'Fallo en la conexión.', 'error');
            $btn.prop('disabled', false).html('<i class="fas fa-floppy-disk"></i> Guardar');
        });
    });

    $('#contGenerales').on('click', '.btn-guardar-gen', function () {
        var clave = $(this).data('clave');
        var valorNuevo = $.trim($('.input-gen[data-clave="' + clave + '"]').val()).replace(',', '.');
        if (clave === 'AlmacenesERP') valorNuevo = $.trim($('.input-gen[data-clave="' + clave + '"]').val());
        $.post(urlGuardarGeneral, { clave: clave, valor: valorNuevo }, function (res) {
            if (res && res.success) { toast('success', res.message); cargar(); }
            else Swal.fire('No se pudo guardar', Log.msgError(res), 'error');
        }).fail(function () { Swal.fire('Error', 'Fallo en la conexión.', 'error'); });
    });

    $('#txtBuscar').on('input', pintarInsumos);
    $('#cboFamilia, #cboVer').on('change', pintarInsumos);

    cargar();
})();
