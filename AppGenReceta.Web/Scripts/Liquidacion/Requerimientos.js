$(document).ready(function () {
    // Inicializar Fechas por defecto (hace tres meses y hoy)
    let hoy = new Date();
    let tresMesesAntes = new Date();
    tresMesesAntes.setMonth(hoy.getMonth() - 3);

    if (!$('#txtDesde').val()) {
        $('#txtDesde').val(tresMesesAntes.toISOString().split('T')[0]);
    }
    if (!$('#txtHasta').val()) {
        $('#txtHasta').val(hoy.toISOString().split('T')[0]);
    }

    $('input[name="optBusqueda"]').change(function () {
        manejarEstadoFiltros();
    });
    manejarEstadoFiltros();

    // Ver si la URL tiene el parámetro np
    let urlParams = new URLSearchParams(window.location.search);
    let urlNP = urlParams.get('np');
    if (urlNP) {
        $('#optNP').prop('checked', true);
        manejarEstadoFiltros();
        $('#txtNP').val(urlNP);
    }

    cargarTabla();

    $('#btnBuscar').click(function () {
        cargarTabla();
    });

    $('#btnConfirmarRecepcion').click(function () {
        confirmarRecepcionFinal();
    });
});

function cargarTabla() {
    if ($.fn.dataTable && $.fn.dataTable.isDataTable('#tblRequerimientos')) {
        $('#tblRequerimientos').DataTable().destroy();
    }

    let opcion = $('input[name="optBusqueda"]:checked').val();
    let desde = $('#txtDesde').val();
    let hasta = $('#txtHasta').val();
    let np = $('#txtNP').val();
    let numReq = $('#txtNumReq').val();

    $('#tblRequerimientos').DataTable({
        "language": {
            "url": "https://cdn.jsdelivr.net/npm/datatables.net-plugins@1.13.6/i18n/es-ES.json"
        },
        "order": [[0, "desc"]],
        "pageLength": 25,
        "ajax": {
            "url": "/Liquidacion/ListarRequerimientosAJAX",
            "type": "POST",
            "data": { opcion: opcion, desde: desde, hasta: hasta, np: np, numReq: numReq },
            "dataSrc": function (json) {
                if (!json.success) {
                    Swal.fire('Error', json.message, 'error');
                    return [];
                }
                return json.data;
            }
        },
        "columns": [
            { "data": "NumRequerimiento", "className": "text-center font-weight-bold text-primary" },
            { "data": "FecCreacion", "className": "text-center" },
            { "data": "Partida", "className": "text-center" },
            { "data": "Observaciones" },
            {
                "data": null,
                "className": "text-center",
                "render": function (data, type, row) {
                    return `<button class="btn btn-warning btn-sm text-white" onclick="abrirVistaPrevia(${row.NumRequerimiento}, '${row.CodOrdPro}', '${row.Motivo}', '${row.Observaciones}')">
                                <i class="fas fa-clipboard-list mr-1"></i> Revisar y Recibir
                            </button>`;
                }
            }
        ]
    });
}

function abrirVistaPrevia(numReq, codOP, motivo, observaciones) {
    $('#hdnNumReq').val(numReq);
    $('#hdnCodOrdPro').val(codOP);
    $('#hdnMotivo').val(motivo);

    $('#spanNumReq').text(numReq);
    $('#spanOp').text(codOP || 'S/N');
    $('#spanObs').text(observaciones || 'Ninguna');

    $('#tblDetalleReq tbody').empty();

    Swal.fire({ title: 'Cargando detalle...', didOpen: () => { Swal.showLoading(); } });

    $.ajax({
        url: '/Liquidacion/ObtenerVistaPreviaReq',
        type: 'POST',
        data: { numReq: numReq, codOrdPro: codOP },
        success: function (res) {
            if (res.success) {
                Swal.close();
                let tbody = $('#tblDetalleReq tbody');
                res.data.forEach(item => {
                    tbody.append(`
                        <tr>
                            <td>${item.CodItem}</td>
                            <td>${item.Nombre}</td>
                            <td class="text-right font-weight-bold">${item.ConsumoRequerido.toFixed(4)}</td>
                            <td class="text-center">${item.Unidad}</td>
                            <td class="text-center">${item.Lote || ''}</td>
                        </tr>
                    `);
                });

                if (res.versiones && res.versiones.length > 1) {
                    $('#divSelectorVersion').show();
                    let cbo = $('#cboDestinoVersion');
                    cbo.empty();
                    res.versiones.forEach(v => {
                        cbo.append(`<option value="${v}">${v}</option>`);
                    });
                    // The backend sorted them putting active/in process first, so we just select the first one.
                    cbo.prop('selectedIndex', 0);
                } else {
                    $('#divSelectorVersion').hide();
                    $('#cboDestinoVersion').empty();
                }

                if (res.items && res.items.length > 0) {
                    let cboItem = $('#cboDestinoItem');
                    cboItem.empty();
                    res.items.forEach(itm => {
                        cboItem.append(`<option value="${itm}">${itm}</option>`);
                    });
                    cboItem.prop('selectedIndex', 0);
                    $('#divSelectorItem').show();
                } else {
                    $('#divSelectorItem').hide();
                    $('#cboDestinoItem').empty();
                }

                $('#modalVistaPrevia').modal('show');
                mostrarAvisoGrupoNP(codOP);
            } else {
                Swal.fire('Error', res.message || 'Ocurrió un error al cargar el detalle.', 'error');
            }
        },
        error: function () {
            Swal.fire('Error', 'Error de conexión con el servidor.', 'error');
        }
    });
}

// Si la NP es secundaria de un grupo, avisar que el insumo se suma a la liquidación de la NP principal
function mostrarAvisoGrupoNP(codOP) {
    $('#avisoGrupoNP').remove();
    $.get('/Liquidacion/ObtenerGrupoDeNP', { np: codOP }, function (res) {
        if (!res || !res.success || !res.principal) return;
        var $aviso = $('<div id="avisoGrupoNP" class="alert alert-info" style="border-radius:8px; font-size:13px; margin-bottom:12px;"></div>');
        $aviso.append('<i class="fas fa-layer-group"></i> ');
        $aviso.append($('<span></span>').text('La NP ' + codOP + ' pertenece al grupo de '));
        $aviso.append($('<b></b>').text(res.principal));
        $aviso.append($('<span></span>').text('. El insumo recibido se sumará a esa liquidación.'));
        $('#tblDetalleReq').closest('.table-responsive, table').first().before($aviso);
    });
}

function confirmarRecepcionFinal() {
    let numReq = $('#hdnNumReq').val();
    let codOP = $('#hdnCodOrdPro').val();
    let motivo = $('#hdnMotivo').val();

    Swal.fire({
        title: '¿Confirmar y recibir requerimiento?',
        text: `Se procesará el requerimiento N° ${numReq} y se actualizará el stock de insumos.`,
        icon: 'question',
        showCancelButton: true,
        confirmButtonColor: '#28a745',
        cancelButtonColor: '#6c757d',
        confirmButtonText: 'Sí, confirmar',
        cancelButtonText: 'Cancelar'
    }).then((result) => {
        if (result.isConfirmed) {
            Swal.fire({
                title: 'Procesando...',
                text: 'Por favor, espere.',
                allowOutsideClick: false,
                didOpen: () => {
                    Swal.showLoading();
                }
            });

            let finalCodOP = codOP;
            if ($('#divSelectorVersion').is(':visible')) {
                finalCodOP = $('#cboDestinoVersion').val();
            }

            let selectedItem = '';
            if ($('#divSelectorItem').is(':visible')) {
                selectedItem = $('#cboDestinoItem').val() || '';
            }

            $.ajax({
                url: '/Liquidacion/ConfirmarRecepcion',
                type: 'POST',
                data: {
                    numRequerimiento: numReq,
                    codOrdPro: finalCodOP,
                    motivo: motivo,
                    item: selectedItem
                },
                success: function (res) {
                    if (res.success) {
                        $('#modalVistaPrevia').modal('hide');
                        Swal.fire(
                            '¡Éxito!',
                            'Requerimiento procesado y stock actualizado.',
                            'success'
                        ).then(() => {
                            // Redirigir al historial
                            window.location.href = '/Liquidacion/MantenimientoProcesoProductivo';
                        });
                    } else {
                        Swal.fire(
                            'Error',
                            res.message || 'Ocurrió un error al procesar el requerimiento.',
                            'error'
                        );
                    }
                },
                error: function () {
                    Swal.fire('Error', 'Error de conexión con el servidor.', 'error');
                }
            });
        }
    });
}

function manejarEstadoFiltros() {
    let opt = $('input[name="optBusqueda"]:checked').val();
    
    // Ocultar todos los divs
    $('#divDesde, #divHasta, #divNumReq, #divNP').hide();
    
    // Limpiar los campos ocultos y habilitar el mostrado
    if (opt == "1") {
        $('#divDesde, #divHasta').show();
        $('#txtNP').val('');
        $('#txtNumReq').val('');
    } else if (opt == "2") {
        $('#divNP').show();
        $('#txtNumReq').val('');
    } else if (opt == "3") {
        $('#divNumReq').show();
        $('#txtNP').val('');
    }
}
