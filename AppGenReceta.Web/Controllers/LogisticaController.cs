using System;
using System.Globalization;
using System.Linq;
using System.Web.Mvc;
using AppGenReceta.BE;
using AppGenReceta.BL;

namespace AppGenReceta.Web.Controllers
{
    /// <summary>
    /// Módulo de Logística: Horizonte de Stock, Consumo Real, Receta vs Fórmula y Parámetros de Reposición.
    /// Accesible por los perfiles Logistica y Administrador.
    /// </summary>
    public class LogisticaController : Controller
    {
        private Logistica_BL bl = new Logistica_BL();

        private const string MsgScript = "No se pudo consultar la información de Logística. Verifique que se haya ejecutado el script Modulo_Logistica.sql. Detalle: ";

        protected override void OnActionExecuting(ActionExecutingContext filterContext)
        {
            string rol = Session["RolUsuario"] != null ? Session["RolUsuario"].ToString() : "";
            if (rol != "Logistica" && rol != "Administrador")
            {
                if (filterContext.HttpContext.Request.IsAjaxRequest())
                {
                    const string msgSesion = "Su sesión expiró o no tiene perfil Logística. Recargue la página e inicie sesión nuevamente.";
                    filterContext.Result = new JsonResult
                    {
                        Data = new { success = false, sesionExpirada = true, message = msgSesion },
                        JsonRequestBehavior = JsonRequestBehavior.AllowGet
                    };
                    return;
                }
                filterContext.Result = new RedirectToRouteResult(new System.Web.Routing.RouteValueDictionary(new { controller = "Home", action = "Index" }));
                return;
            }

            // Cabecera del layout (Bienvenido, correo, perfil y Cerrar Sesión) en todas las vistas del módulo
            ViewBag.Usuario = Session["NombreUsuario"];
            ViewBag.Correo = Session["CorreoUsuario"];

            base.OnActionExecuting(filterContext);
        }

        private JsonResult JsonGrande(object data)
        {
            return new JsonResult { Data = data, MaxJsonLength = int.MaxValue, JsonRequestBehavior = JsonRequestBehavior.AllowGet };
        }

        private static DateTime LeerFecha(string valor, DateTime porDefecto)
        {
            DateTime f;
            return DateTime.TryParseExact(valor ?? "", "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out f) ? f : porDefecto;
        }

        private string Usuario()
        {
            return Session["NombreUsuario"] != null ? Session["NombreUsuario"].ToString() : "";
        }

        // ==========================================
        // VISTAS
        // ==========================================
        public ActionResult Index() { return View(); }
        public ActionResult Horizonte() { return View(); }
        public ActionResult ConsumoReal() { return View(); }
        public ActionResult RecetaVsFormula() { return View(); }
        public ActionResult Parametros() { return View(); }

        // ==========================================
        // HORIZONTE DE STOCK
        // ==========================================
        [HttpGet]
        public JsonResult ObtenerHorizonte(int semanas = 8, string baseStock = "ERP", string cliente = "")
        {
            try
            {
                var h = bl.CalcularHorizonte(semanas, baseStock, cliente);
                return JsonGrande(new
                {
                    success = true,
                    h.FechaCalculo, h.BaseStock, h.Semanas, h.AnticipacionDias, h.EtiquetasSemanas, h.Insumos, h.Clientes,
                    h.NPsProyectadas, h.NPsNoEstimables, h.PrendasProyectadas, h.PrendasNoEstimables,
                    h.ComprarYa, h.Pronto, h.MontoSugeridoUSD,
                    Detalle = h.Detalle.Select(d => new
                    {
                        d.NP, d.Cliente, d.EstiloPropio, d.EstiloCliente, d.Prendas, d.CodInsumo,
                        Kg = Math.Round(d.Gramos / 1000m, 3),
                        GramosPorPrenda = Math.Round(d.GramosPorPrenda, 3),
                        ConsumidoKg = Math.Round(d.ConsumidoG / 1000m, 3),
                        d.Confianza,
                        FechaEstampado = d.FechaEstampado.ToString("dd/MM/yyyy"),
                        FechaDespacho = d.FechaDespacho.ToString("dd/MM/yyyy")
                    }),
                    NoEstimables = h.NoEstimables.Select(n => new
                    {
                        n.NP, n.Cliente, n.EstiloPropio, n.EstiloCliente, n.Prendas,
                        FechaEstampado = n.FechaEstampado.ToString("dd/MM/yyyy"),
                        FechaDespacho = n.FechaDespacho.ToString("dd/MM/yyyy")
                    })
                });
            }
            catch (System.Data.SqlClient.SqlException ex)
            {
                return JsonGrande(new { success = false, message = MsgScript + ex.Message });
            }
            catch (Exception ex)
            {
                return JsonGrande(new { success = false, message = ex.Message });
            }
        }

        [HttpGet]
        public ActionResult ExportarHorizonte(int semanas = 8, string baseStock = "ERP", string cliente = "")
        {
            try
            {
                var h = bl.CalcularHorizonte(semanas, baseStock, cliente);
                using (var package = new OfficeOpenXml.ExcelPackage())
                {
                    // Hoja 1: resumen por insumo
                    var ws = package.Workbook.Worksheets.Add("Horizonte");
                    ws.Cells[1, 1].Value = "Horizonte de Stock - " + h.Semanas + " semanas - stock base " + (h.BaseStock == "APP" ? "aplicativo" : "ERP")
                                           + (string.IsNullOrEmpty(cliente) ? "" : " - cliente " + cliente) + " - calculado " + h.FechaCalculo;
                    ws.Cells[1, 1].Style.Font.Bold = true;

                    var cab = new System.Collections.Generic.List<string> { "Estado", "Código", "Descripción", "Unidad", "Stock ERP", "Stock aplicativo" };
                    cab.AddRange(h.EtiquetasSemanas);
                    cab.AddRange(new[] { "Demanda total (kg)", "Cobertura (días)", "Fecha quiebre", "Lead time (días)", "Stock seguridad (días)",
                                         "Punto de pedido (kg)", "Sugerido (kg)", "Precio últ. compra", "Moneda", "Monto sugerido", "NP", "% confianza alta" });
                    for (int c = 0; c < cab.Count; c++) ws.Cells[3, c + 1].Value = cab[c];
                    ws.Cells[3, 1, 3, cab.Count].Style.Font.Bold = true;

                    int fila = 4;
                    foreach (var i in h.Insumos)
                    {
                        int c = 1;
                        ws.Cells[fila, c++].Value = i.Estado;
                        ws.Cells[fila, c++].Value = i.CodInsumo;
                        ws.Cells[fila, c++].Value = i.Descripcion;
                        ws.Cells[fila, c++].Value = i.Unidad;
                        ws.Cells[fila, c++].Value = i.StockERP;
                        ws.Cells[fila, c++].Value = i.StockApp;
                        foreach (var s in i.DemandaSemanas) ws.Cells[fila, c++].Value = s;
                        ws.Cells[fila, c++].Value = i.DemandaTotalKg;
                        ws.Cells[fila, c++].Value = i.CoberturaDias;
                        ws.Cells[fila, c++].Value = i.FechaQuiebre;
                        ws.Cells[fila, c++].Value = i.LeadTimeDias;
                        ws.Cells[fila, c++].Value = i.StockSeguridadDias;
                        ws.Cells[fila, c++].Value = i.PuntoPedidoKg;
                        ws.Cells[fila, c++].Value = i.SugeridoKg;
                        ws.Cells[fila, c++].Value = i.PrecioUltCompra;
                        ws.Cells[fila, c++].Value = i.Moneda;
                        ws.Cells[fila, c++].Value = i.MontoSugerido;
                        ws.Cells[fila, c++].Value = i.NPs;
                        ws.Cells[fila, c++].Value = i.PctConfianzaAlta;
                        fila++;
                    }
                    ws.Cells[3, 1, Math.Max(fila - 1, 3), cab.Count].AutoFilter = true;
                    ws.Cells[ws.Dimension.Address].AutoFitColumns();

                    // Hoja 2: detalle por NP
                    var wd = package.Workbook.Worksheets.Add("Detalle NP");
                    string[] cabD = { "NP", "Cliente", "Estilo propio", "Estilo cliente", "Prendas", "Fecha estampado", "Fecha despacho", "Insumo", "Kg proyectados", "g/prenda", "Ya consumido (kg)", "Confianza" };
                    for (int c = 0; c < cabD.Length; c++) wd.Cells[1, c + 1].Value = cabD[c];
                    wd.Cells[1, 1, 1, cabD.Length].Style.Font.Bold = true;
                    fila = 2;
                    foreach (var d in h.Detalle)
                    {
                        wd.Cells[fila, 1].Value = d.NP;
                        wd.Cells[fila, 2].Value = d.Cliente;
                        wd.Cells[fila, 3].Value = d.EstiloPropio;
                        wd.Cells[fila, 4].Value = d.EstiloCliente;
                        wd.Cells[fila, 5].Value = d.Prendas;
                        wd.Cells[fila, 6].Value = d.FechaEstampado.ToString("dd/MM/yyyy");
                        wd.Cells[fila, 7].Value = d.FechaDespacho.ToString("dd/MM/yyyy");
                        wd.Cells[fila, 8].Value = d.CodInsumo;
                        wd.Cells[fila, 9].Value = Math.Round(d.Gramos / 1000m, 3);
                        wd.Cells[fila, 10].Value = Math.Round(d.GramosPorPrenda, 3);
                        wd.Cells[fila, 11].Value = Math.Round(d.ConsumidoG / 1000m, 3);
                        wd.Cells[fila, 12].Value = d.Confianza;
                        fila++;
                    }
                    if (wd.Dimension != null) wd.Cells[wd.Dimension.Address].AutoFitColumns();

                    // Hoja 3: NP no estimables
                    var wn = package.Workbook.Worksheets.Add("NP sin receta");
                    string[] cabN = { "NP", "Cliente", "Estilo propio", "Estilo cliente", "Prendas", "Fecha estampado", "Fecha despacho" };
                    for (int c = 0; c < cabN.Length; c++) wn.Cells[1, c + 1].Value = cabN[c];
                    wn.Cells[1, 1, 1, cabN.Length].Style.Font.Bold = true;
                    fila = 2;
                    foreach (var n in h.NoEstimables)
                    {
                        wn.Cells[fila, 1].Value = n.NP;
                        wn.Cells[fila, 2].Value = n.Cliente;
                        wn.Cells[fila, 3].Value = n.EstiloPropio;
                        wn.Cells[fila, 4].Value = n.EstiloCliente;
                        wn.Cells[fila, 5].Value = n.Prendas;
                        wn.Cells[fila, 6].Value = n.FechaEstampado.ToString("dd/MM/yyyy");
                        wn.Cells[fila, 7].Value = n.FechaDespacho.ToString("dd/MM/yyyy");
                        fila++;
                    }
                    if (wn.Dimension != null) wn.Cells[wn.Dimension.Address].AutoFitColumns();

                    return File(package.GetAsByteArray(), "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                "Horizonte_Stock_" + DateTime.Now.ToString("yyyyMMdd_HHmm") + ".xlsx");
                }
            }
            catch (Exception ex)
            {
                return Content("No se pudo generar el Excel: " + ex.Message);
            }
        }

        // ==========================================
        // CONSUMO REAL
        // ==========================================
        [HttpGet]
        public JsonResult ObtenerConsumoReal(string desde, string hasta)
        {
            try
            {
                DateTime d = LeerFecha(desde, new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1).AddMonths(-5));
                DateTime h = LeerFecha(hasta, DateTime.Today);
                var r = bl.ObtenerConsumoReal(d, h);
                return JsonGrande(new { success = true, r.PorMes, r.PorTecnica, r.PorCliente });
            }
            catch (System.Data.SqlClient.SqlException ex)
            {
                return JsonGrande(new { success = false, message = MsgScript + ex.Message });
            }
            catch (Exception ex)
            {
                return JsonGrande(new { success = false, message = ex.Message });
            }
        }

        [HttpGet]
        public ActionResult ExportarConsumoReal(string desde, string hasta)
        {
            try
            {
                DateTime d = LeerFecha(desde, new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1).AddMonths(-5));
                DateTime h = LeerFecha(hasta, DateTime.Today);
                var r = bl.ObtenerConsumoReal(d, h);
                using (var package = new OfficeOpenXml.ExcelPackage())
                {
                    var ws = package.Workbook.Worksheets.Add("Consumo por mes");
                    string[] cab = { "Mes", "Código", "Descripción", "Kg producción", "Kg desarrollo", "Precio últ. compra", "Moneda", "Monto" };
                    for (int c = 0; c < cab.Length; c++) ws.Cells[1, c + 1].Value = cab[c];
                    ws.Cells[1, 1, 1, cab.Length].Style.Font.Bold = true;
                    int fila = 2;
                    foreach (var m in r.PorMes)
                    {
                        ws.Cells[fila, 1].Value = m.Mes;
                        ws.Cells[fila, 2].Value = m.CodInsumo;
                        ws.Cells[fila, 3].Value = m.Descripcion;
                        ws.Cells[fila, 4].Value = m.KgProduccion;
                        ws.Cells[fila, 5].Value = m.KgDesarrollo;
                        ws.Cells[fila, 6].Value = m.PrecioUltCompra;
                        ws.Cells[fila, 7].Value = m.Moneda;
                        ws.Cells[fila, 8].Value = m.Monto;
                        fila++;
                    }
                    if (ws.Dimension != null) ws.Cells[ws.Dimension.Address].AutoFitColumns();

                    foreach (var hoja in new[] { new { Nombre = "g por prenda - técnica", Datos = r.PorTecnica, Titulo = "Técnica" },
                                                 new { Nombre = "g por prenda - cliente", Datos = r.PorCliente, Titulo = "Cliente" } })
                    {
                        var wg = package.Workbook.Worksheets.Add(hoja.Nombre);
                        string[] cabG = { hoja.Titulo, "Fórmulas", "Prendas", "Kg", "g/prenda" };
                        for (int c = 0; c < cabG.Length; c++) wg.Cells[1, c + 1].Value = cabG[c];
                        wg.Cells[1, 1, 1, cabG.Length].Style.Font.Bold = true;
                        fila = 2;
                        foreach (var g in hoja.Datos)
                        {
                            wg.Cells[fila, 1].Value = g.Grupo;
                            wg.Cells[fila, 2].Value = g.Formulas;
                            wg.Cells[fila, 3].Value = g.Prendas;
                            wg.Cells[fila, 4].Value = g.Kg;
                            wg.Cells[fila, 5].Value = Math.Round(g.GramosPorPrenda, 3);
                            fila++;
                        }
                        if (wg.Dimension != null) wg.Cells[wg.Dimension.Address].AutoFitColumns();
                    }

                    return File(package.GetAsByteArray(), "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                "Consumo_Real_" + DateTime.Now.ToString("yyyyMMdd_HHmm") + ".xlsx");
                }
            }
            catch (Exception ex)
            {
                return Content("No se pudo generar el Excel: " + ex.Message);
            }
        }

        // ==========================================
        // RECETA VS FORMULA
        // ==========================================
        [HttpGet]
        public JsonResult ObtenerRecetaVsFormula(string desde, string hasta)
        {
            try
            {
                DateTime d = LeerFecha(desde, DateTime.Today.AddMonths(-6));
                DateTime h = LeerFecha(hasta, DateTime.Today);
                var r = bl.ObtenerRecetaVsFormula(d, h);
                return JsonGrande(new { success = true, r.TotalFormulas, r.FormulasConReceta, r.TotalRecetas, r.RecetasConFormula, r.Detalle, r.Ranking });
            }
            catch (System.Data.SqlClient.SqlException ex)
            {
                return JsonGrande(new { success = false, message = MsgScript + ex.Message });
            }
            catch (Exception ex)
            {
                return JsonGrande(new { success = false, message = ex.Message });
            }
        }

        // ==========================================
        // PARAMETROS DE REPOSICION
        // ==========================================
        [HttpGet]
        public JsonResult ObtenerParametros()
        {
            try
            {
                return JsonGrande(new { success = true, generales = bl.ListarParametrosGenerales(), insumos = bl.ListarParametrosInsumo() });
            }
            catch (System.Data.SqlClient.SqlException ex)
            {
                return JsonGrande(new { success = false, message = MsgScript + ex.Message });
            }
            catch (Exception ex)
            {
                return JsonGrande(new { success = false, message = ex.Message });
            }
        }

        [HttpPost]
        public JsonResult GuardarParametroInsumo(string codInsumo, int? leadTimeDias, int? stockSeguridadDias, string loteMinimoKg, bool activo = true)
        {
            try
            {
                // El lote llega como texto con punto decimal (independiente de la cultura del servidor)
                decimal lote;
                decimal? loteMin = null;
                if (!string.IsNullOrWhiteSpace(loteMinimoKg))
                {
                    if (!decimal.TryParse(loteMinimoKg.Replace(',', '.'), NumberStyles.Number, CultureInfo.InvariantCulture, out lote))
                        return Json(new { success = false, message = "El lote mínimo no es un número válido." });
                    loteMin = lote;
                }

                var p = new LOG_ParametroInsumoBE
                {
                    CodInsumo = codInsumo,
                    LeadTimeDias = leadTimeDias,
                    StockSeguridadDias = stockSeguridadDias,
                    LoteMinimoKg = loteMin,
                    Activo = activo
                };
                var r = bl.GuardarParametroInsumo(p, Usuario());
                return Json(new { success = r.Exito, message = r.Mensaje });
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }

        [HttpPost]
        public JsonResult GuardarParametroGeneral(string clave, string valor)
        {
            try
            {
                var r = bl.GuardarParametroGeneral(clave, valor, Usuario());
                return Json(new { success = r.Exito, message = r.Mensaje });
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }
    }
}
