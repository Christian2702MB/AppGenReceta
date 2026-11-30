using AppGenReceta.BE;
using AppGenReceta.BL;
using AppGenReceta.HL;
//Agregar 09/01/2026

using Microsoft.Owin.Security;
using System;
using System.Collections.Generic;
using System.Configuration;
using System.Linq;
using System.Web;
using System.Web.Mvc;

//--- Fin ---

namespace AppGenReceta.Web.Controllers
{
    //[Authorize]
    public class HomeController : Controller
    {
        static string urlPaginaWeb = ConfigurationManager.AppSettings["URLPaginaWeb"];
        static string urlCitaVigilante = ConfigurationManager.AppSettings["URLCitaVigilante"];
        //[AllowAnonymous]
        // GET: Home
        public ActionResult Index()
        {
            Session.Clear();
            Session.Abandon();
            return View();
        }

        public ActionResult Logout()
        {
            // 1. Limpiar todas las variables de sesión
            Session.Clear();
            Session.Abandon();
            Session.RemoveAll();

            // 2. Limpiar la cookie de autenticación (Forms o OWIN)
            if (Request.IsAuthenticated)
            {
                var authManager = HttpContext.GetOwinContext().Authentication;
                authManager.SignOut();
            }
            // Elimina la cookie de autenticación si existe
            if (Request.Cookies["ASP.NET_SessionId"] != null)
            {
                Response.Cookies["ASP.NET_SessionId"].Value = string.Empty;
                Response.Cookies["ASP.NET_SessionId"].Expires = DateTime.Now.AddMonths(-20);
            }

            // 3. Redirigir al Login (Index)
            return RedirectToAction("Index", "Home");
        }

        [HttpPost]
        public ActionResult Ingresar(UsuarioBE usuario)
        {
            Object result;
            try
            {
                VisitaBE item = new VisitaBE();
                VisitaBL visitaBL = new VisitaBL();

                if (String.IsNullOrEmpty(usuario.NombreUsuario))
                {
                    result = new { result = "warning", title = "Campo Requerido", message = "Usuario es un campo requerido" };
                    return Json(result);
                }
                if (String.IsNullOrEmpty(usuario.Clave))
                {
                    result = new { result = "warning", title = "Campo Requerido", message = "Contraseña es un campo requerido" };
                    return Json(result);
                }
                UsuarioBL usuarioBL = new UsuarioBL();
                UsuarioBE usuarioLogueado = usuarioBL.ValidarUsuario(usuario);

                if (usuarioLogueado != null)
                {
                    if (usuarioLogueado.Correo != "")
                    {
                        Session["Usuario"] = usuarioLogueado;
                        Session["NombreUsuario"] = usuarioLogueado.Nombres + " " + usuarioLogueado.ApellidoPaterno + " " + usuarioLogueado.ApellidoMaterno;
                        Session["CorreoUsuario"] = usuarioLogueado.Correo;
                        Session["Documento"] = usuarioLogueado.Documento;

                        Session["Cod_Usuario"] = usuarioLogueado.Cod_Usuario;
                        Session["Cod_Fabrica"] = usuarioLogueado.Cod_Fabrica;
                        Session["Tip_Trabajador"] = usuarioLogueado.Tip_Trabajador;
                        Session["Cod_Trabajador"] = usuarioLogueado.Cod_Trabajador;

                        //Session["UsuariosComercial"] = usuarioBL.ConcatenarCorreos("Comercial");
                        //Session["UsuariosUDP"] = usuarioBL.ConcatenarCorreos("UDP");
                        //Session["UsuariosUDPMuestras"] = usuarioBL.ConcatenarCorreos("UDPMuestras");

                        //17/03/2026 roles
                        Session["RolUsuario"] = usuarioLogueado.NombreRol;
                        if (usuarioLogueado.NombreRol == "Estampado")
                        {
                            result = new { result = "success", title = "Satisfactorio", message = "Ingresó Correctamente.", action = Url.Action("Index", "InsumoEstampado") };
                        }
                        else if (usuarioLogueado.NombreRol == "Liquidador")
                        {
                            result = new { result = "success", title = "Satisfactorio", message = "Ingresó Correctamente.", action = Url.Action("Index", "Liquidacion") };
                        }
                        else if (usuarioLogueado.NombreRol == "Aprobador Mermas" || usuarioLogueado.NombreRol == "Aprobador Insumos")
                        {
                            result = new { result = "success", title = "Satisfactorio", message = "Ingresó Correctamente.", action = Url.Action("Index", "Movimientos") };
                        }
                        else if (usuarioLogueado.NombreRol == "Logistica")
                        {
                            result = new { result = "success", title = "Satisfactorio", message = "Ingresó Correctamente.", action = Url.Action("Index", "Logistica") };
                        }
                        else
                        {
                            result = new { result = "success", title = "Satisfactorio", message = "Ingresó Correctamente.", action = Url.Action("MenuProveedor", "Home") };
                        }
                        return Json(result, JsonRequestBehavior.AllowGet);
                    }
                    else
                    {
                        result = new { result = "error", title = "Error", message = "Usuario y/o contraseña incorrectos." };
                        return Json(result);
                    }
                }
                else
                {
                    result = new { result = "error", title = "Error", message = "Usuario y/o contraseña invalidos." };
                    return Json(result);
                }
            }
            catch (Exception ex)
            {
                result = new { result = "error", title = "Error", message = "Lo sentimos, hubo un problema no esperado. Vuelva a intentar por favor." + ex.Message };
                return Json(result);
            }
        }

        [HttpGet]
        [NoCache]
        public ActionResult MantenimientoVisitas(string start = null, string end = null, bool verEliminados = false, string q = null, int pagina = 1)
        {
            try
            {
                if (Session["Usuario"] == null)
                    return RedirectToAction("Index", "Home");

                ViewBag.Usuario = Session["NombreUsuario"];
                ViewBag.Correo = Session["CorreoUsuario"];
                ViewBag.CabeceraRuc = Session["CabeceraRuc"];

                return View(CargarListadoMantenimiento(start, end, verEliminados, q, pagina));
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        /// <summary>
        /// Fragmento HTML con la barra de resultados, la tabla y el paginador. Lo pide el JS de Mantenimiento de Recetas
        /// al buscar, cambiar de fechas o de página, sin recargar toda la pantalla.
        /// </summary>
        [HttpGet]
        [NoCache]
        public ActionResult MantenimientoVisitasTabla(string start = null, string end = null, string q = null, int pagina = 1)
        {
            if (Session["Usuario"] == null)
                return new HttpStatusCodeResult(401, "Sesión expirada.");
            try
            {
                return PartialView("_TablaMantenimiento", CargarListadoMantenimiento(start, end, false, q, pagina));
            }
            catch (Exception ex)
            {
                return new HttpStatusCodeResult(500, ex.Message.Replace("\r", " ").Replace("\n", " "));
            }
        }

        private const int TamPaginaMantenimiento = 50;

        /// <summary>
        /// Carga el listado de Mantenimiento de Recetas y deja en ViewBag lo que necesita la vista.
        /// Recetas activas: una página de 50 filas. Sin texto filtra por rango de fechas; con texto busca en todo
        /// el historial e ignora las fechas. Papelera (solo Administrador): todo el rango, sin paginar.
        /// </summary>
        private List<VisitaBE> CargarListadoMantenimiento(string start, string end, bool verEliminados, string q, int pagina)
        {
            VisitaBL visitaBL = new VisitaBL();

            // Fechas por defecto (últimos 3 meses) o las enviadas por la UI; un valor inválido vuelve al por defecto
            DateTime desde, hasta;
            if (!DateTime.TryParseExact(start, "yyyy-MM-dd", null, System.Globalization.DateTimeStyles.None, out desde))
                desde = DateTime.Now.AddMonths(-3);
            if (!DateTime.TryParseExact(end, "yyyy-MM-dd", null, System.Globalization.DateTimeStyles.None, out hasta))
                hasta = DateTime.Now;

            ViewBag.FechaInicio = desde.ToString("yyyy-MM-dd");
            ViewBag.FechaFin = hasta.ToString("yyyy-MM-dd");

            // Formatear a dd/MM/yyyy para la Base de Datos
            string fechaInicioDB = desde.ToString("dd/MM/yyyy");
            string fechaFinDB = hasta.ToString("dd/MM/yyyy");

            q = (q ?? "").Trim();
            if (q.Length > 100) q = q.Substring(0, 100);
            ViewBag.Texto = q;

            bool esPapelera = verEliminados && Session["RolUsuario"] != null && Session["RolUsuario"].ToString() == "Administrador";
            ViewBag.VerEliminados = esPapelera;

            if (esPapelera)
            {
                List<VisitaBE> eliminadas = visitaBL.ListarRecetasEliminadas(fechaInicioDB, fechaFinDB);
                ViewBag.Paginado = false;
                ViewBag.Total = eliminadas.Count;
                return eliminadas;
            }

            PaginaRecetasBE p;
            try
            {
                p = visitaBL.ListarRecetasMantenimientoPaginado(fechaInicioDB, fechaFinDB, q, pagina < 1 ? 1 : pagina, TamPaginaMantenimiento);
            }
            catch (System.Data.SqlClient.SqlException ex) when (ex.Number == 2812)
            {
                // 2812 = el procedimiento no existe: el script Buscar_Recetas_Mantenimiento.sql aún no se ejecutó.
                // Se mantiene el listado anterior por rango (sin búsqueda global ni paginación) para no dejar la pantalla caída.
                List<VisitaBE> porRango = visitaBL.ListarRecetasGeneradas(fechaInicioDB, fechaFinDB);
                ViewBag.Texto = "";
                ViewBag.Paginado = false;
                ViewBag.Total = porRango.Count;
                return porRango;
            }
            ViewBag.Paginado = true;
            ViewBag.Total = p.Total;
            ViewBag.Pagina = p.Pagina;
            ViewBag.TamPagina = p.TamPagina;
            ViewBag.TotalPaginas = p.TotalPaginas;
            return p.Items;
        }

        [HttpGet]
        public JsonResult ObtenerRecetaCompleta(int id)
        {
            try
            {
                VisitaBL bl = new VisitaBL();
                // Cabecera, colores e insumos. Si la receta tiene NP aprobada (Sincronizar NP), trae esa NP y la marca
                // NPAprobada para que la pantalla deje NP y prendas en solo lectura.
                VisitaBE entidad = bl.ObtenerRecetaParaEdicion(id);

                return Json(new { success = true, data = entidad }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        [HttpGet]
        public JsonResult ObtenerCodigoInsumo(string dato)
        {
            VisitaBL bl = new VisitaBL();
            var insumo = bl.ListarInsumos().FirstOrDefault(x => $"{x.CodigoInsumo} {x.Descripcion}".Trim().ToUpper() == dato.Trim().ToUpper());

            return Json(new
            {
                CodigoInsumo = insumo?.CodigoInsumo ?? "",
                Descripcion = insumo?.Descripcion ?? "",
                Unid_Med = insumo?.Unid_Med ?? "",
                Stock = insumo?.Stock ?? ""
            }, JsonRequestBehavior.AllowGet);
        }

        [HttpGet]
        public JsonResult BuscarInsumosSelect2(string q)
        {
            VisitaBL bl = new VisitaBL();
            var insumos = bl.ListarInsumos();

            if (!string.IsNullOrEmpty(q))
            {
                q = q.Trim().ToUpper();
                insumos = insumos.Where(x => x.Descripcion.ToUpper().Contains(q) || x.CodigoInsumo.ToUpper().Contains(q)).ToList();
            }

            var result = insumos.Take(100).Select(x => new
            {
                id = x.CodigoInsumo + " " + x.Descripcion,
                text = x.CodigoInsumo + " " + x.Descripcion
            });

            return Json(new { items = result }, JsonRequestBehavior.AllowGet);
        }

        [HttpPost]
        public JsonResult ListarTemporadasPorCliente(string cliente)
        {
            try
            {
                VisitaBL visitaBL = new VisitaBL();
                // Utiliza el método que ya tienes creado en tu BL
                var lista = visitaBL.ListarTemporadaPorCliente(cliente);
                return Json(new { success = true, data = lista });
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }

        // Liquidación de Insumos - Estampado (Mockup)
        public ActionResult Liquidacion_Insumos()
        {
            if (Session["Usuario"] != null)
            {
                ViewBag.Usuario = Session["NombreUsuario"];
                ViewBag.Correo = Session["CorreoUsuario"];
            }
            ViewBag.SessionID = Session.SessionID;
            return View();
        }

        [NoCache]
        public ActionResult Visita() //String id, String pCod_OrdPro, String pSecuencia
        {
            VisitaBL visitaBL = new VisitaBL();
            VisitaBE item = new VisitaBE();

            try
            {
                if (Session["Usuario"] != null)
                {
                    ViewBag.Usuario = Session["NombreUsuario"];
                    ViewBag.Correo = Session["CorreoUsuario"];
                    ViewBag.DNI = Session["Documento"];
                    //ViewBag.Cliente = Session["Cliente"];

                    //lstNPS = visitaBL.ListarNPS();
                    //ViewBag.data = lstNPS;

                    //lstDatosNPS = visitaBL.ListarDatosPorCadaNP();
                    //Session["DatosNPS"] = lstDatosNPS;

                    //ViewBag.Tecnicas = visitaBL.ListarTecnicas();
                    // Implementación de caché para Clientes (expira en 1 hora) para optimizar carga
                    var cacheClientes = System.Web.HttpContext.Current.Cache["ListaClientes"];
                    if (cacheClientes == null)
                    {
                        cacheClientes = visitaBL.ListarCliente();
                        if (cacheClientes != null)
                        {
                            System.Web.HttpContext.Current.Cache.Insert("ListaClientes", cacheClientes, null, 
                                DateTime.Now.AddHours(1), System.Web.Caching.Cache.NoSlidingExpiration);
                        }
                    }
                    ViewBag.Cliente = cacheClientes;

                    //ViewBag.Conceptos = visitaBL.ListarConceptos();

                    ////Datos
                    //lstEstilo = visitaBL.ListarEstilo();
                    //ViewBag.Estilo = lstEstilo;

                }
                else
                {
                    return RedirectToAction("Index", "Home");
                }
                return View(item);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        [HttpPost]
        public JsonResult RegistrarVisitaCompletaEditar(VisitaBE entidad)
        {
            try
            {
                // Validar que la entidad no sea nula
                if (entidad == null)
                {
                    return Json(new { result = "error", message = "Los datos de la receta están vacíos." });
                }

                VisitaBL bl = new VisitaBL();

                // El método RegistrarRecetaAnidada debe enviar el XML al SP.
                // Si entidad.Dato (IdVisita) es > 0, el SP hará UPDATE.
                // Si entidad.Dato es "0" o null, el SP hará INSERT.
                bool rpta = bl.ActualizarRecetaCompleta(entidad);

                if (rpta)
                    return Json(new { result = "success", message = "La receta y sus insumos se actualizaron correctamente." });
                else
                    return Json(new { result = "error", message = "Ocurrió un error en la base de datos." });
            }
            catch (Exception ex)
            {
                return Json(new { result = "error", message = ex.Message });
            }
        }

        [HttpPost]
        public JsonResult RegistrarVisitaCompleta(VisitaBE entidad)
        {
            try
            {
                string usuarioAuditoria = Session["NombreUsuario"] != null ? Session["NombreUsuario"].ToString() : "ADMIN_SISTEMA";

                // 1. Validaciones de servidor
                if (entidad == null || entidad.Colores == null || entidad.Colores.Count == 0)
                    return Json(new { result = "error", message = "Datos incompletos" });

                // 2. Llamada a la Capa de Negocio (BL)
                VisitaBL bl = new VisitaBL();
                bool rpta = bl.RegistrarRecetaAnidada(entidad, usuarioAuditoria);

                if (rpta)
                    return Json(new { result = "success", message = "La receta y sus insumos se generaron correctamente." });
                else
                    return Json(new { result = "error", message = "Ocurrió un error en la base de datos." });
            }
            catch (Exception ex)
            {
                return Json(new { result = "error", message = ex.Message });
            }
        }

        [HttpPost]
        public JsonResult EliminarVisita(int id, string comentario)
        {
            try
            {
                // Obtenemos el usuario que realiza la acción desde la sesión
                string usuarioAuditoria = Session["NombreUsuario"] != null ? Session["NombreUsuario"].ToString() : "ADMIN_SISTEMA";

                VisitaBL visitaBL = new VisitaBL();
                bool exito = visitaBL.EliminarVisita(id, comentario, usuarioAuditoria);

                if (exito)
                {
                    return Json(new { success = true, message = "Registro eliminado correctamente." });
                }
                else
                {
                    return Json(new { success = false, message = "No se pudo eliminar el registro." });
                }
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = "Error interno: " + ex.Message });
            }
        }

        [HttpGet]
        [NoCache]
        public ActionResult MenuProveedor() //
        {
            List<VisitaBE> lstVisitas = new List<VisitaBE>();
            Object result;

            try
            {
                if (Session["Usuario"] != null)
                {
                    ViewBag.Usuario = Session["NombreUsuario"];
                    ViewBag.Correo = Session["CorreoUsuario"];
                    ViewBag.CabeceraRuc = Session["CabeceraRuc"];
                    ViewBag.Cliente = Session["Cliente"];
                }
                else
                {
                    return RedirectToAction("Index", "Home");
                }
            }
            catch (Exception ex)
            {
                result = new { result = "error", title = "Error", message = "Lo sentimos, hubo un problema no esperado. Vuelva a intentar por favor." + ex.Message };
                return Json(result);
            }
            return View(lstVisitas);
        }

        // ── BÚSQUEDA POR ITEM: Endpoint para el modo "Búsqueda por Item" ──────
        // Creado 08/05/2026 - CMendez
        [HttpGet]
        public JsonResult BuscarDatosPorItem(string item)
        {
            if (string.IsNullOrWhiteSpace(item) || item.Trim().Length < 3)
                return Json(new List<object>(), JsonRequestBehavior.AllowGet);

            try
            {
                VisitaBL visitaBL = new VisitaBL();
                var datosCompletos = visitaBL.BuscarDatosPorItem(item.Trim());

                // Mapeamos a un objeto anónimo con propiedades para el JS
                var resultado = new
                {
                    Cabecera = datosCompletos.Cabecera.Select(x => new
                    {
                        CodItem       = x.CodItem,
                        CodCliente    = x.CodCliente,
                        CodTemcli     = x.CodTemcli,
                        Ubicacion     = x.Ubicacion,
                        CodTecnica    = x.CodTecnica,
                        DescripcionTecnica = x.DescripcionTecnica
                    }).ToList(),
                    Estilos = datosCompletos.Estilos.Select(x => new
                    {
                        CodEstiloCliente = x.CodEstiloCliente,
                        CodEstiloPropio = x.CodEstiloPropio
                    }).ToList(),
                    Combos = datosCompletos.Combos,
                    ClienteEspecial = datosCompletos.ClienteEspecial
                };

                return Json(resultado, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { error = true, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }
        // ─────────────────────────────────────────────────────────────────────

        // =====================================================================
        // ENDPOINTS: REGISTRO DE CONSUMO DESARROLLO (MODAL)
        // =====================================================================
        [HttpGet]
        public JsonResult ObtenerSaldosDesarrolloInsumo(string np, string codInsumo, string nombreColor, int? idVisita = null)
        {
            try
            {
                var saldos = new Liquidacion_BL().ObtenerSaldosPopup(np, codInsumo, nombreColor, idVisita);
                return Json(new { success = true, data = saldos }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        [HttpPost]
        public JsonResult RegistrarConsumoDesarrollo(LIQ_OperacionBE ope)
        {
            try
            {
                if (Session["NombreUsuario"] == null)
                    return Json(new { success = false, message = "Sesión expirada" });

                var bl = new Liquidacion_BL();
                ope.Usuario = Session["NombreUsuario"].ToString();
                
                // Forzar campos estandarizados para Laboratorio
                ope.TipoOperacion = "Consumo Desarrollo";
                ope.FuenteConsumo = "Stock Inicial"; // Extrae del stock original asignado al laboratorio

                bool res = bl.RegistrarOperacion(ope);
                return Json(new { success = res });
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }

        [HttpPost]
        public JsonResult EliminarConsumoDesarrollo(int idOperacion, string motivo)
        {
            try
            {
                if (Session["NombreUsuario"] == null)
                    return Json(new { success = false, message = "Sesión expirada" });

                string usuario = Session["NombreUsuario"].ToString();
                var bl = new Liquidacion_BL();
                bool res = bl.AnularOperacion(idOperacion, motivo, usuario);

                if (res)
                    return Json(new { success = true, message = "El consumo fue anulado correctamente." });
                else
                    return Json(new { success = false, message = "No se encontró la operación o ya fue anulada." });
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }
        // =====================================================================

        #region Corregir SCTR

        // HomeController.cs 17/03/2026
        [HttpGet]
        [OutputCache(Duration = 60, VaryByParam = "cliente;temporada;estilo;item")]
        public JsonResult ListarConceptosPendientes(string cliente, string temporada, string estilo, string item)
        {
            try
            {
                var lista = new VisitaBL().ListarConceptosPendientes(cliente, temporada, estilo, item);
                return Json(lista, JsonRequestBehavior.AllowGet);
            }
            catch (Exception)
            {
                return Json(new List<string>(), JsonRequestBehavior.AllowGet);
            }
        }

        // HomeController.cs 30/03/2026
        [HttpGet]
        [OutputCache(Duration = 60, VaryByParam = "cliente;temporada;estilo;item")]
        public JsonResult ListarTecnicas(string cliente, string temporada, string estilo, string item)
        {
            try
            {
                var lista = new VisitaBL().ListarTecnicas(cliente, temporada, estilo, item);
                return Json(lista, JsonRequestBehavior.AllowGet);
            }
            catch (Exception)
            {
                return Json(new List<string>(), JsonRequestBehavior.AllowGet);
            }
        }

        // HomeController.cs 30/03/2026
        [HttpGet]
        [OutputCache(Duration = 60, VaryByParam = "cliente;temporada;estilo;item")]
        public JsonResult ListarUbicacionPendientes(string cliente, string temporada, string estilo, string item)
        {
            try
            {
                var lista = new VisitaBL().ListarUbicacionPendientes(cliente, temporada, estilo, item);
                return Json(lista, JsonRequestBehavior.AllowGet);
            }
            catch (Exception)
            {
                return Json(new List<string>(), JsonRequestBehavior.AllowGet);
            }
        }

        //Inicio 27/03/26
        [HttpGet]
        [OutputCache(Duration = 300, VaryByParam = "cliente;temporada;estiloPropio")]
        public JsonResult ListarItems(string cliente, string temporada, string estiloPropio)
        {
            try
            {
                VisitaBL visitaBL = new VisitaBL();
                List<ItemBE> lstItems = visitaBL.ListarItems(cliente, temporada, estiloPropio);
                return Json(lstItems, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { error = true, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        // 13/05/2026 - CMendez: Obtener Ubicación y Técnica filtrando por Item
        // Reutiliza el SP SP_LISTAR_ITEMS (ya mapeado con Ubicacion y NombreTecnica)
        [HttpGet]
        public JsonResult ObtenerUbicacionTecnicaPorItem(string cliente, string temporada, string estiloPropio, string codItem)
        {
            try
            {
                VisitaBL visitaBL = new VisitaBL();
                List<ItemBE> lstItems = visitaBL.ListarItems(cliente, temporada, estiloPropio);

                // Filtrar por el CodItem seleccionado en la vista
                var itemEncontrado = lstItems.FirstOrDefault(x => x.CodItem.Trim().Equals((codItem ?? "").Trim(), StringComparison.OrdinalIgnoreCase));

                if (itemEncontrado != null)
                {
                    return Json(new
                    {
                        success = true,
                        ubicacion = itemEncontrado.Ubicacion ?? "",
                        tecnica = itemEncontrado.NombreTecnica ?? ""
                    }, JsonRequestBehavior.AllowGet);
                }

                return Json(new { success = false, message = "Item no encontrado en la lista" }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        [HttpGet]
        public JsonResult ListarEstilos(string cliente, string temporada)
        {
            try
            {
                VisitaBL visitaBL = new VisitaBL();
                List<EstiloBE> lstEstilos = visitaBL.ListarEstilos(cliente, temporada);

                // Al retornar esto, el JS recibirá exactamente las 4 propiedades de EstiloBE
                return Json(lstEstilos, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { error = true, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        [HttpGet]
        public JsonResult ListarTodosLosEstilos()
        {
            try
            {
                VisitaBL visitaBL = new VisitaBL();
                List<EstiloBE> lstEstilos = visitaBL.ListarTodosLosEstilos();
                return new JsonResult()
                {
                    Data = lstEstilos,
                    MaxJsonLength = int.MaxValue,
                    JsonRequestBehavior = JsonRequestBehavior.AllowGet
                };
            }
            catch (Exception ex)
            {
                return Json(new { error = true, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        [HttpGet]
        public JsonResult ObtenerDatosEstiloInverso(string estiloBuscar, bool esPropio)
        {
            try
            {
                VisitaBL visitaBL = new VisitaBL();
                VisitaBE obj = visitaBL.ObtenerDatosEstiloInverso(estiloBuscar, esPropio);
                return Json(obj, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { error = true, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        [HttpGet]
        public JsonResult BuscarEstilosInversoAjax(string q, bool esPropio)
        {
            try
            {
                VisitaBL visitaBL = new VisitaBL();
                // Si la búsqueda viene en null, Select2 está recién abriendo sin tipear
                string queryStr = string.IsNullOrEmpty(q) ? "" : q;
                List<EstiloBE> lstEstilos = visitaBL.BuscarEstilosInversoAjax(queryStr, esPropio);

                // Formatear la lista explícitamente para el plugin Select2
                var select2Data = lstEstilos.Select(e => new
                {
                    id = esPropio ? e.CodEstiloPropio : e.CodEstiloCliente,
                    text = esPropio ? e.CodEstiloPropio : e.CodEstiloCliente
                }).Distinct();

                return Json(new { results = select2Data }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { error = true, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        //Fin 27/03/26


        // Nuevo método AJAX
        [HttpGet]
        public JsonResult ListarCombosPorEstilo(string cliente, string temporada, string estilo)
        {
            try
            {
                // Lógica de negocio para obtener la lista de combos en base al estilo, cliente y temporada.
                VisitaBL visitaBL = new VisitaBL();
                List<string> lstCombos = visitaBL.ListarCombosPorEstilo(cliente, temporada, estilo);

                return Json(lstCombos, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { error = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        ////[HttpGet]
        //[HttpPost]
        //public JsonResult ListarFiltrosPorClienteTemporada(string cliente, string temporada)
        //{
        //    try
        //    {
        //        VisitaBL visitaBL = new VisitaBL();
        //        var estilos = visitaBL.ListarEstilosPorClienteTemporada(cliente, temporada);
        //        //var estilosPropios = visitaBL.ListarEstilosPorClienteTemporada(cliente, temporada);
        //        var items = visitaBL.ListarItemsPorClienteTemporada(cliente, temporada);

        //        return Json(new { success = true, estilos = estilos, items = items });
        //    }
        //    catch (Exception ex)
        //    {
        //        return Json(new { success = false, message = ex.Message });
        //    }
        //}

        [NoCache]
        public ActionResult VisitaCorregirSCTR(String id, bool preadonly = false)
        {
            VisitaBL visitaBL = new VisitaBL();
            VisitaBE item = new VisitaBE();
            //ViewBag.ListarInsumos = new SelectList(visitaBL.ListarInsumos(), "CodigoInsumo", "CodigoInsumo");            
            //List<NPBE> lstNPS = new List<NPBE>();
            //List<NPBE> lstDatosNPS = new List<NPBE>();
            DateTime dt;
            try
            {
                if (Session["Usuario"] != null)
                {
                    ViewBag.Usuario = Session["NombreUsuario"];
                    ViewBag.Correo = Session["CorreoUsuario"];
                    ViewBag.DNI = Session["Documento"];
                    //ViewBag.Cliente = Session["Cliente"];

                    // --- CAMBIO CLAVE AQUÍ ---
                    if (!string.IsNullOrEmpty(id))
                    {
                        // Buscamos la información real de la receta usando el ID
                        item = visitaBL.ObtenerRecetaPorId(Convert.ToInt32(id));
                        
                        if (item == null)
                        {
                            item = new VisitaBE();
                            TempData["ErrorMsg"] = "La receta no pudo ser cargada. Es posible que esté eliminada y el procedimiento almacenado actual no la retorne.";
                        }

                        // Implementación de caché para Conceptos (expira en 1 hora) para optimizar carga
                        var cacheConceptos = System.Web.HttpContext.Current.Cache["ListaConceptos"];
                        if (cacheConceptos == null)
                        {
                            cacheConceptos = visitaBL.ListarConceptos();
                            if (cacheConceptos != null)
                            {
                                System.Web.HttpContext.Current.Cache.Insert("ListaConceptos", cacheConceptos, null, 
                                    DateTime.Now.AddHours(1), System.Web.Caching.Cache.NoSlidingExpiration);
                            }
                        }
                        ViewBag.Conceptos = cacheConceptos;

                        // Pasamos el ID a la vista mediante un ViewBag para el campo hidden
                        ViewBag.IdEditar = id;
                        
                        // Optimización de Carga: Serializar modelo aquí mismo para JavaScript
                        ViewBag.JsonReceta = Newtonsoft.Json.JsonConvert.SerializeObject(new { success = true, data = item });

                        // Si viene de "Cerrar" o si la visita ya tiene datos de cierre en BD
                        ViewBag.IsReadOnly = preadonly || !string.IsNullOrEmpty(item.FechaCierre);

                        // Si la fecha viene como 05/03/2026, la pasamos a 2026-03-05
                        if (!string.IsNullOrEmpty(item.FechaUDP))
                        {                            
                            if (DateTime.TryParseExact(item.FechaUDP, "dd/mm/yyyy", null, System.Globalization.DateTimeStyles.None, out dt))
                            {
                                item.FechaUDP = dt.ToString("yyyy-MM-dd");
                            }
                        }
                    }
                    // --------------------------
                    // lstNPS borrado por optimización

                    //lstDatosNPS = visitaBL.ListarDatosPorCadaNP();
                    //Session["DatosNPS"] = lstDatosNPS;
                }
                else
                {
                    return RedirectToAction("Index", "Home");
                }
                return View(item);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }


        [HttpPost]
        public JsonResult CambiarEstadoAuditoria(int id, bool cerrar, string comentario)
        {
            if (Session["RolUsuario"] == null || Session["RolUsuario"].ToString() != "Administrador")
            {
                return Json(new { success = false, message = "No tiene permisos para realizar esta acción. Se requiere perfil Administrador." });
            }
            try
            {
                VisitaBL bl = new VisitaBL();
                string usuarioActual = Session["NombreUsuario"]?.ToString() ?? "SISTEMA";
                // Pasamos el comentario a la lógica de negocio
                bool exito = bl.ActualizarEstadoAuditoria(id, usuarioActual, cerrar, comentario);
                //return Json(new { success = exito });
                return Json(new { success = true, message = "Estado actualizado correctamente." });
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }

        //Inicio de Mantemiento de Roles
        //17/03/26
        [NoCache]
        public ActionResult MantenimientoRoles()
        {
            if (Session["Usuario"] != null)
            {
                ViewBag.Usuario = Session["NombreUsuario"];
                ViewBag.Correo = Session["CorreoUsuario"];
                ViewBag.CabeceraRuc = Session["CabeceraRuc"];
            }
            if (Session["RolUsuario"] == null || Session["RolUsuario"].ToString() != "Administrador")
            {
                return RedirectToAction("Index", "Home"); // Expulsar si no es Admin
            }
            return View();
        }

        [HttpGet]
        public JsonResult ListarUsuariosRoles()
        {
            try
            {
                var lista = new VisitaBL().ListarUsuariosRoles();
                // Devolvemos un objeto con la propiedad "data" para que el JS lo itere correctamente
                return Json(new { data = lista }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { data = new List<UsuarioBE>(), message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        [HttpPost]
        public JsonResult ActualizarRol(int idUsuario, int idRol)
        {
            try
            {
                // Validación en Backend: Evita que alguien modifique roles inyectando código
                if (Session["RolUsuario"] == null || Session["RolUsuario"].ToString() != "Administrador")
                {
                    return Json(new { success = false, message = "Acceso denegado. Solo un Administrador puede cambiar roles." });
                }

                bool exito = new VisitaBL().ActualizarRol(idUsuario, idRol);

                if (exito)
                {
                    return Json(new { success = true, message = "Rol actualizado correctamente." });
                }
                else
                {
                    return Json(new { success = false, message = "No se encontró el usuario o no hubo cambios." });
                }
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }
        //Fin de Mantemiento de Roles

        // ==========================================
        // SINCRONIZAR NP / PRENDAS DE RECETAS DESDE EL ERP (solo Administrador)
        // ==========================================
        private bool EsAdministrador()
        {
            return Session["RolUsuario"] != null && Session["RolUsuario"].ToString() == "Administrador";
        }

        // ==========================================
        // ASIGNAR ESTILO A RECETAS SIN ESTILO (Administrador y Editor)
        // ==========================================
        private bool PuedeAsignarEstilo()
        {
            string rol = Session["RolUsuario"] != null ? Session["RolUsuario"].ToString() : "";
            return rol == "Administrador" || rol == "Editor";
        }

        [HttpGet]
        public JsonResult ListarSugerenciasEstilo(int id)
        {
            try
            {
                if (!PuedeAsignarEstilo())
                    return Json(new { success = false, message = "No tiene permisos para asignar estilos." }, JsonRequestBehavior.AllowGet);

                var lista = new VisitaBL().ListarSugerenciasEstilo(id);
                return Json(new { success = true, data = lista }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        /// <summary>
        /// Búsqueda manual de pares (estilo cliente, estilo propio) por texto, para cuando el sugerido no alcanza.
        /// </summary>
        [HttpGet]
        public JsonResult BuscarParesEstilo(string q)
        {
            try
            {
                if (!PuedeAsignarEstilo())
                    return Json(new { success = false, message = "No tiene permisos para asignar estilos." }, JsonRequestBehavior.AllowGet);

                q = (q ?? "").Trim();
                if (q.Length < 3)
                    return Json(new { success = true, data = new List<EstiloBE>() }, JsonRequestBehavior.AllowGet);

                var bl = new VisitaBL();
                var pares = bl.BuscarEstilosInversoAjax(q, true)
                    .Concat(bl.BuscarEstilosInversoAjax(q, false))
                    .GroupBy(e => e.CodEstiloCliente + "|" + e.CodEstiloPropio)
                    .Select(g => g.First())
                    .Take(30)
                    .Select(e => new { CodEstiloCliente = e.CodEstiloCliente, CodEstiloPropio = e.CodEstiloPropio })
                    .ToList();
                return Json(new { success = true, data = pares }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        [HttpPost]
        public JsonResult AsignarEstiloReceta(int id, string estilo, string estiloPropio)
        {
            try
            {
                if (!PuedeAsignarEstilo())
                    return Json(new { success = false, message = "Acceso denegado. Solo Administrador o Editor pueden asignar estilos." });

                string usuario = Session["Cod_Usuario"] != null ? Session["Cod_Usuario"].ToString() : (Session["NombreUsuario"] != null ? Session["NombreUsuario"].ToString() : "SISTEMA");
                ResultadoOperacionBE r = new VisitaBL().AsignarEstiloReceta(id, estilo, estiloPropio, usuario);
                return Json(new { success = r.Exito, message = r.Mensaje });
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }

        [NoCache]
        public ActionResult SincronizarNPRecetas()
        {
            if (Session["Usuario"] == null || !EsAdministrador())
                return RedirectToAction("Index", "Home");

            ViewBag.Usuario = Session["NombreUsuario"];
            ViewBag.Correo = Session["CorreoUsuario"];
            ViewBag.FechaInicio = DateTime.Now.AddMonths(-3).ToString("yyyy-MM-dd");
            ViewBag.FechaFin = DateTime.Now.ToString("yyyy-MM-dd");
            return View();
        }

        [HttpGet]
        public JsonResult ListarCandidatasNPRecetas(string start, string end)
        {
            try
            {
                if (!EsAdministrador())
                    return Json(new { success = false, message = "Acceso denegado." }, JsonRequestBehavior.AllowGet);

                DateTime fIni, fFin;
                DateTime? inicio = DateTime.TryParseExact(start, "yyyy-MM-dd", null, System.Globalization.DateTimeStyles.None, out fIni) ? fIni : (DateTime?)null;
                DateTime? fin = DateTime.TryParseExact(end, "yyyy-MM-dd", null, System.Globalization.DateTimeStyles.None, out fFin) ? fFin : (DateTime?)null;

                var lista = new VisitaBL().ListarCandidatasNPRecetas(inicio, fin);
                return new JsonResult
                {
                    Data = new { success = true, data = lista },
                    MaxJsonLength = int.MaxValue,
                    JsonRequestBehavior = JsonRequestBehavior.AllowGet
                };
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        public class AprobacionNPReceta
        {
            public int IdRecetas { get; set; }
            /// <summary>NP principal.</summary>
            public string NP { get; set; }
            /// <summary>NP secundarias del grupo (pueden venir vacías).</summary>
            public List<string> Secundarias { get; set; }
            /// <summary>
            /// True solo cuando la persona aprobó una fila "Revisar" una por una y marcó "Entiendo el riesgo".
            /// Sin esto, el servidor rechaza las aprobaciones con motivos de revisión (VisitaBL.MotivosRevisionNP).
            /// </summary>
            public bool ConfirmaRiesgo { get; set; }
        }

        [HttpPost]
        public JsonResult AprobarNPRecetas(List<AprobacionNPReceta> items)
        {
            try
            {
                if (!EsAdministrador())
                    return Json(new { success = false, message = "Acceso denegado. Solo un Administrador puede aprobar." });

                if (items == null || items.Count == 0)
                    return Json(new { success = false, message = "No hay recetas seleccionadas." });

                string usuario = Session["Cod_Usuario"] != null ? Session["Cod_Usuario"].ToString() : Session["NombreUsuario"].ToString();
                var bl = new VisitaBL();
                var resultados = items.Select(i =>
                {
                    var secundarias = i.Secundarias ?? new List<string>();
                    ResultadoOperacionBE r;

                    // Aprobaciones de riesgo (NP cerrada, sin el ítem o producción → muestra): solo una por una y con confirmación
                    if (!i.ConfirmaRiesgo)
                    {
                        List<string> motivos = bl.MotivosRevisionAprobacionNP(i.IdRecetas, i.NP);
                        if (motivos.Count > 0)
                        {
                            r = new ResultadoOperacionBE
                            {
                                Exito = false,
                                Mensaje = "Requiere revisión individual: " + string.Join(" ", motivos)
                            };
                            return new { idRecetas = i.IdRecetas, np = i.NP, secundarias = secundarias, exito = r.Exito, mensaje = r.Mensaje, prendas = r.Valor };
                        }
                    }

                    try
                    {
                        // Guarda el grupo completo: principal + secundarias, prendas = suma del grupo
                        r = bl.GuardarGrupoNPReceta(i.IdRecetas, i.NP, secundarias, usuario);
                    }
                    catch (System.Data.SqlClient.SqlException) when (secundarias.Count == 0)
                    {
                        // Script de grupos aún no ejecutado: se mantiene la aprobación de una sola NP
                        r = bl.ActualizarNPPrendasReceta(i.IdRecetas, i.NP, usuario);
                    }
                    return new { idRecetas = i.IdRecetas, np = i.NP, secundarias = secundarias, exito = r.Exito, mensaje = r.Mensaje, prendas = r.Valor };
                }).ToList();

                int ok = resultados.Count(r => r.exito);
                return Json(new
                {
                    success = ok > 0,
                    message = ok + " de " + resultados.Count + " receta(s) actualizada(s).",
                    resultados = resultados
                });
            }
            catch (Exception ex)
            {
                return Json(new { success = false, message = ex.Message });
            }
        }



        #endregion

        //Evitar el retorno con el botón "Atrás" (Caché)
        //El problema del botón "atrás" es que el navegador guarda una copia local(caché)
        //de la página.Para evitarlo, debemos decirles a las páginas que no se almacenen en caché.
        //La forma más efectiva y limpia es crear un Action Filter personalizado para que no tengas
        //que repetir código en cada método.
        public class NoCacheAttribute : ActionFilterAttribute
        {
            public override void OnResultExecuting(ResultExecutingContext filterContext)
            {
                var response = filterContext.HttpContext.Response;
                response.Cache.SetExpires(DateTime.UtcNow.AddDays(-1));
                response.Cache.SetValidUntilExpires(false);
                response.Cache.SetRevalidation(HttpCacheRevalidation.AllCaches);
                response.Cache.SetCacheability(HttpCacheability.NoCache);
                response.Cache.SetNoStore();

                base.OnResultExecuting(filterContext);
            }
        }

    }
}