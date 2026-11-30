// ==========================================
// ASIGNAR ESTILO A RECETAS SIN ESTILO
// Sugerido del ERP por ítem/combo/temporada + búsqueda manual. Nunca se asigna sin confirmar.
// ==========================================
function escHtmlEstilo(t) {
    return $('<div>').text(t == null ? '' : String(t)).html();
}

function filaEstiloHtml(cli, prop, detalleHtml, marcado) {
    var valor = escHtmlEstilo(cli + '|' + prop);
    return '<label style="display:block; text-align:left; border:1px solid #e2e8f0; border-radius:8px; padding:8px 10px; margin:0 0 6px; cursor:pointer; font-weight:normal;">' +
        '<input type="radio" name="swEstilo" value="' + valor + '"' + (marcado ? ' checked' : '') + ' style="margin-right:8px;">' +
        '<strong>' + escHtmlEstilo(prop) + '</strong> <span style="color:#64748b;">(estilo cliente ' + escHtmlEstilo(cli) + ')</span>' +
        (detalleHtml ? '<div style="margin-top:3px;">' + detalleHtml + '</div>' : '') +
        '</label>';
}

function etiquetasSugerencia(s) {
    var colores = { Alta: 'success', Media: 'warning', Baja: 'default' };
    var h = '<span class="label label-' + (colores[s.Confianza] || 'default') + '">Confianza ' + escHtmlEstilo(s.Confianza) + '</span> ';
    if (s.CoincideCombo) h += '<span class="label label-info">Coincide combo</span> ';
    if (s.CoincideTemporada) h += '<span class="label label-info">Coincide temporada</span> ';
    if (s.Origen === 'CLIENTE-TEMPORADA') h += '<span class="label label-default">Por cliente y temporada</span>';
    return h;
}

function asignarEstilo(btn) {
    var d = $(btn).data();
    var id = d.id;

    Swal.fire({ title: 'Buscando sugeridos...', allowOutsideClick: false, didOpen: function () { Swal.showLoading(); } });

    $.get('/Home/ListarSugerenciasEstilo', { id: id }, function (res) {
        if (!res.success) {
            Swal.fire('Error', res.message, 'error');
            return;
        }
        var sug = res.data || [];
        var unicoAlto = sug.length === 1 && sug[0].Confianza === 'Alta';

        var html = '<div style="text-align:left; font-size:13px; background:#f8fafc; border-radius:8px; padding:8px 10px; margin-bottom:10px;">' +
            '<b>Cliente:</b> ' + escHtmlEstilo(d.cliente) + '<br>' +
            '<b>Temporada:</b> ' + escHtmlEstilo(d.temporada) + '<br>' +
            '<b>Ítem:</b> ' + escHtmlEstilo(d.item) + ' &nbsp; <b>Combo:</b> ' + escHtmlEstilo(d.combo) + '</div>';

        if (sug.length === 0) {
            html += '<div class="alert alert-warning" style="text-align:left; font-size:13px;">El ERP no tiene estilos sugeridos para este ítem y combo. Búsquelo manualmente.</div>';
        } else {
            html += '<div style="text-align:left; font-weight:600; margin-bottom:6px;">Sugeridos (' + sug.length + ')</div>';
            if (!unicoAlto) {
                html += '<div class="alert alert-info" style="text-align:left; font-size:13px; padding:6px 10px;">Revise la elección: ' +
                    (sug.length > 1 ? 'hay más de un estilo posible.' : 'la coincidencia no es completa.') + '</div>';
            }
            sug.forEach(function (s, i) {
                html += filaEstiloHtml(s.CodEstiloCliente, s.CodEstiloPropio, etiquetasSugerencia(s), unicoAlto && i === 0);
            });
        }

        html += '<div style="text-align:left; font-weight:600; margin:10px 0 6px;">Buscar otro estilo</div>' +
            '<input id="swBuscarEstilo" type="text" class="swal2-input" style="margin:0 0 8px; width:100%;" placeholder="Código de estilo cliente o propio (mínimo 3 letras)">' +
            '<div id="swResultadosEstilo" style="max-height:180px; overflow:auto;"></div>';

        Swal.fire({
            title: 'Asignar estilo a la receta',
            html: html,
            width: 620,
            showCancelButton: true,
            confirmButtonText: 'Asignar estilo',
            cancelButtonText: 'Cancelar',
            didOpen: function () {
                var temporizador = null;
                $('#swBuscarEstilo').on('input', function () {
                    var q = $(this).val();
                    clearTimeout(temporizador);
                    temporizador = setTimeout(function () {
                        if (q.trim().length < 3) { $('#swResultadosEstilo').empty(); return; }
                        $.get('/Home/BuscarParesEstilo', { q: q }, function (r) {
                            var cont = $('#swResultadosEstilo').empty();
                            if (!r.success) { cont.html('<div class="text-danger">' + escHtmlEstilo(r.message) + '</div>'); return; }
                            if (!r.data.length) { cont.html('<div class="text-muted">Sin resultados.</div>'); return; }
                            r.data.forEach(function (p) { cont.append(filaEstiloHtml(p.CodEstiloCliente, p.CodEstiloPropio, '', false)); });
                        });
                    }, 400);
                });
            },
            preConfirm: function () {
                var v = $('input[name="swEstilo"]:checked').val();
                if (!v) {
                    Swal.showValidationMessage('Seleccione un estilo.');
                    return false;
                }
                return v;
            }
        }).then(function (result) {
            if (!result.isConfirmed) return;
            var partes = result.value.split('|');

            Swal.fire({ title: 'Asignando...', allowOutsideClick: false, didOpen: function () { Swal.showLoading(); } });
            $.post('/Home/AsignarEstiloReceta', { id: id, estilo: partes[0], estiloPropio: partes[1] }, function (r) {
                if (r.success) {
                    Swal.fire('Estilo asignado', 'La receta ya puede recibir su NP en Sincronizar NP.', 'success').then(function () { location.reload(); });
                } else {
                    Swal.fire('No se pudo asignar', r.message, 'error');
                }
            }).fail(function () {
                Swal.fire('Error', 'Error de comunicación con el servidor.', 'error');
            });
        });
    }).fail(function () {
        Swal.fire('Error', 'Error de comunicación con el servidor.', 'error');
    });
}

function eliminarVisita(id) {
    Swal.fire({
        title: '¿Eliminar registro?',
        text: "Esta acción moverá el registro al historial. Debe ingresar un motivo.",
        icon: 'warning',
        input: 'textarea',
        inputPlaceholder: 'Ingrese el motivo de la eliminación...',
        showCancelButton: true,
        confirmButtonColor: '#d33',
        cancelButtonColor: '#3085d6',
        confirmButtonText: 'Sí, eliminar',
        cancelButtonText: 'Cancelar',
        inputValidator: (value) => {
            if (!value) {
                return '¡El comentario es obligatorio para eliminar!';
            }
        }
    }).then((result) => {
        if (result.value) {
            const comentarioUsuario = result.value;

            Swal.fire({
                title: 'Eliminando...',
                didOpen: () => { Swal.showLoading(); }
            });

            // Llamada al servidor
            $.post("/Home/EliminarVisita", {
                id: id,
                comentario: comentarioUsuario
            }, function (res) {
                if (res.success) {
                    Swal.fire('¡Eliminado!', 'El registro ha sido movido al historial.', 'success').then(() => {
                        location.reload();
                    });
                } else {
                    Swal.fire('Error', res.message, 'error');
                }
            }).fail(function () {
                Swal.fire('Error', 'Error de comunicación con el servidor.', 'error');
            });
        }
    });
}

//$(document).ready(function () {
//    cargarTablaRecetas();
//});

//function cargarTablaRecetas() {
//    $.get("/Home/ListarRecetas", function (res) {
//        $("#tblRecetas tbody").empty();
//        res.data.forEach(item => {
//            $("#tblRecetas tbody").append(`
//                <tr>
//                    <td>${item.Dato}</td>
//                    <td><b>${item.NP}</b></td>
//                    <td>${item.Tecnica}</td>
//                    <td>${item.Concepto}</td>
//                    <td>${item.Ubicacion}</td>
//                    <td>${item.FechaUDP}</td>
//                    <td>
//                        <button class="btn btn-sm btn-info" onclick="irAEditar('${item.Dato}')">
//                            <i class="fas fa-edit"></i>
//                        </button>
//                        <button class="btn btn-sm btn-danger" onclick="eliminarReceta('${item.Dato}')">
//                            <i class="fas fa-trash"></i>
//                        </button>
//                    </td>
//                </tr>
//            `);
//        });
//    });
//}

//function irAEditar(id) {
//    // Redirige al formulario principal pasando el ID por URL
//    window.location.href = "/Home/Visita?id=" + id;
//}

//function irAEditar(id) {
//    let timerInterval;
//    Swal.fire({
//        title: 'Cargando información...',
//        html: 'Iniciando sesión de edición en <b></b> milisegundos.',
//        timer: 2000, // Tiempo estimado o hasta que cambie la página
//        timerProgressBar: true,
//        didOpen: () => {
//            Swal.showLoading();
//            const b = Swal.getHtmlContainer().querySelector('b');
//            timerInterval = setInterval(() => {
//                b.textContent = Swal.getTimerLeft();
//            }, 100);
//        },
//        willClose: () => {
//            clearInterval(timerInterval);
//        }
//    });

//    // Redirige después de un pequeño delay para que se vea el efecto o directo
//    setTimeout(() => {
//        window.location.href = "/Home/VisitaCorregirSCTR/" + id;
//    }, 500);
//}

//function editarReceta(id) {
//    $.get("/Home/CargarReceta", { id: id }, function (res) {
//        if (res.success) {
//            const d = res.data;

//            // 1. Cabecera
//            $("#txtNP").val(d.NP);
//            $("#ddlTecnica").val(d.Tecnica);
//            $("#txtOperario").val(d.Operario);

//            // 2. Fecha (Convertir DD/MM/YYYY a YYYY-MM-DD para el input date)
//            if (d.FechaUDP) {
//                let p = d.FechaUDP.split('/');
//                $("#dtFechaUDP").val(`${p[2]}-${p[1]}-${p[0]}`);
//            }

//            // 3. Radios Horizontales
//            $(`input[name='concepto'][value='${d.Concepto}']`).prop('checked', true);
//            $(`input[name='ubicacion'][value='${d.Ubicacion}']`).prop('checked', true);

//            // 4. Detalle de Colores e Insumos
//            recetaMaster.Colores = d.Colores;
//            actualizarTablaColores(); // Esta función debe limpiar el div y hacer append de los colores cargados

//            Swal.fire("Cargado", "Puedes editar los datos ahora", "info");
//        }
//    });
//}