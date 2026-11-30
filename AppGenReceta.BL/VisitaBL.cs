using AppGenReceta.BE;
using AppGenReceta.DA;
using System;
using System.Collections.Generic;
using System.Data;
using System.Data.SqlClient;
using System.Security.Cryptography;
using System.Text.RegularExpressions;

namespace AppGenReceta.BL
{
    public class VisitaBL
    {
       

        #region SQlServer_Receta
        public List<NPBE> ListarNPS()
        {
            VisitaDA visitaDA = new VisitaDA();
            try
            {
                return visitaDA.ListarNPS();
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public bool ActualizarEstadoAuditoria(int idVisita, string usuario, bool cerrar, string comentario)
        {
            VisitaDA visitaDA = new VisitaDA();
            try
            {
                // No se cierra una receta con colores sin prueba de envío a producción: la fórmula saldría en 0
                if (cerrar)
                {
                    List<string> sinPrincipal = visitaDA.ListarColoresSinPruebaPrincipal(idVisita);
                    if (sinPrincipal.Count > 0)
                    {
                        throw new Exception("No se puede cerrar la receta: " + sinPrincipal.Count +
                            " color(es) tienen pruebas con gramos pero ninguna marcada como envío para producción (" +
                            string.Join(", ", sinPrincipal) + "). Abra la receta, marque la prueba de cada color y guarde.");
                    }
                }
                return visitaDA.ActualizarEstadoAuditoria(idVisita, usuario, cerrar, comentario);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public List<NPBE> ListarCliente()
        {
            VisitaDA visitaDA = new VisitaDA();
            try
            {
                return visitaDA.ListarCliente();
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }
        
        public List<NPBE> ListarDatosPorCadaNP()
        {
            VisitaDA visitaDA = new VisitaDA();
            try
            {
                return visitaDA.ListarDatosPorCadaNP();
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }
        
        public bool RegistrarRecetaAnidada(VisitaBE entidad, string usuario)
        {
            VisitaDA visitaDA = new VisitaDA();
            try
            {
                return visitaDA.RegistrarRecetaAnidada(entidad, usuario);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public bool EliminarVisita(int id, string comentario, string usuario)
        {
            try
            {
                return new VisitaDA().EliminarVisita(id, comentario, usuario);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }
        public bool ActualizarRecetaCompleta(VisitaBE entidad)
        {
            VisitaDA visitaDA = new VisitaDA();
            try
            {
                AplicarNPAprobada(visitaDA, entidad);
                return visitaDA.ActualizarRecetaCompleta(entidad);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        /// <summary>
        /// Si la receta tiene una NP aprobada en Sincronizar NP, la NP y las prendas no se toman del formulario:
        /// se guardan la NP principal y la suma de prendas del grupo aprobado. Así, editar la receta (por ejemplo,
        /// con "S/O" o "PP. S" en el campo NP - MV) ya no borra la NP de producción. Si ya estaba pisada, se repara.
        /// </summary>
        private static void AplicarNPAprobada(VisitaDA visitaDA, VisitaBE entidad)
        {
            int idRecetas;
            if (entidad == null || !int.TryParse(entidad.Dato, out idRecetas) || idRecetas <= 0) return;

            NPAprobadaRecetaBE aprobada = visitaDA.ObtenerNPAprobadaReceta(idRecetas);
            if (aprobada == null) return;

            entidad.NP = aprobada.NP;
            entidad.PrendasReq = aprobada.Prendas.ToString();
        }

        /// <summary>
        /// Receta para la pantalla de edición. Si tiene NP aprobada, muestra la NP y las prendas del grupo aprobado
        /// (aunque la receta las tenga pisadas) y marca NPAprobada para dejar esos campos en solo lectura.
        /// </summary>
        public VisitaBE ObtenerRecetaParaEdicion(int idRecetas)
        {
            VisitaDA visitaDA = new VisitaDA();
            VisitaBE entidad = visitaDA.ObtenerRecetaPorId(idRecetas);
            if (entidad == null) return null;

            NPAprobadaRecetaBE aprobada = visitaDA.ObtenerNPAprobadaReceta(idRecetas);
            if (aprobada != null)
            {
                entidad.NPAprobada = true;
                entidad.NP = aprobada.NP;
                entidad.PrendasReq = aprobada.Prendas.ToString();
                entidad.NPGrupoAprobado = string.Join(", ", aprobada.NPs);
            }
            return entidad;
        }
        

        public List<RecetaInsumoBE> ListarInsumos()
        {
            VisitaDA visitaDA = new VisitaDA();
            try
            {
                return visitaDA.ListarInsumos();
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public List<string> ListarTecnicas(string cliente, string temporada, string estilo, string item)
        {
            VisitaDA visitaDA = new VisitaDA();
            try
            {
                return visitaDA.ListarTecnicas(cliente, temporada, estilo, item);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public VisitaBE ObtenerRecetaPorId(int idVisita)
        {
            return new VisitaDA().ObtenerRecetaPorId(idVisita);
        }

        public List<VisitaBE> ListarRecetasGeneradas(string fechaInicio, string fechaFin)
        {
            return new VisitaDA().ListarRecetasGeneradas(fechaInicio, fechaFin);
        }

        public PaginaRecetasBE ListarRecetasMantenimientoPaginado(string fechaInicio, string fechaFin, string texto, int pagina, int tamPagina)
        {
            return new VisitaDA().ListarRecetasMantenimientoPaginado(fechaInicio, fechaFin, texto, pagina, tamPagina);
        }

        public List<VisitaBE> ListarRecetasEliminadas(string fechaInicio, string fechaFin)
        {
            return new VisitaDA().ListarRecetasEliminadas(fechaInicio, fechaFin);
        }

        //agregado 11/03/2026
        public List<string> ListarConceptos()
        {
            return new VisitaDA().ListarConceptos();
        }

        // VisitaBL.cs 17/03/2026
        public List<string> ListarConceptosPendientes(string cliente, string temporada, string estilo, string item)
        {
            return new VisitaDA().ListarConceptosPendientes(cliente, temporada, estilo, item);
        }
        
        // VisitaBL.cs 30/03/2026
        public List<string> ListarUbicacionPendientes(string cliente, string temporada, string estilo, string item)
        {
            return new VisitaDA().ListarUbicacionPendientes(cliente, temporada, estilo, item);
        }

        // VisitaBL.cs 17/03/2026
        public List<string> ListarCombosPorEstilo(string cliente, string temporada, string estilo)
        {
            return new VisitaDA().ListarCombosPorEstilo(cliente, temporada, estilo);
        }

        //public List<string> ListarEstilosPorClienteTemporada(string cliente, string temporada)
        //{
        //    return new VisitaDA().ListarEstilosPorClienteTemporada(cliente, temporada);
        //}

        // Inicio 27/03/23
        public List<ItemBE> ListarItems(string cliente, string temporada, string estiloPropio)
        {
            try
            {
                return new VisitaDA().ListarItems(cliente, temporada, estiloPropio);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public List<EstiloBE> ListarEstilos(string cliente, string temporada)
        {
            try
            {
                return new VisitaDA().ListarEstilos(cliente, temporada);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public List<EstiloBE> ListarTodosLosEstilos()
        {
            try
            {
                return new VisitaDA().ListarTodosLosEstilos();
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public VisitaBE ObtenerDatosEstiloInverso(string estiloBuscar, bool esPropio)
        {
            try
            {
                return new VisitaDA().ObtenerDatosEstiloInverso(estiloBuscar, esPropio);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public List<EstiloBE> BuscarEstilosInversoAjax(string q, bool esPropio)
        {
            try
            {
                return new VisitaDA().BuscarEstilosInversoAjax(q, esPropio);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }
        // Fin 27/03/23

        public List<string> ListarItemsPorClienteTemporada(string cliente, string temporada)
        {
            return new VisitaDA().ListarItemsPorClienteTemporada(cliente, temporada);
        }
                    
        public List<string> ListarTemporadaPorCliente(string cliente)
        {
            return new VisitaDA().ListarTemporadaPorCliente(cliente);
        }

        public List<RecetaCandidataNPBE> ListarCandidatasNPRecetas(DateTime? fechaInicio, DateTime? fechaFin)
        {
            try
            {
                return new VisitaDA().ListarCandidatasNPRecetas(fechaInicio, fechaFin);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public List<SugerenciaEstiloBE> ListarSugerenciasEstilo(int idRecetas)
        {
            try
            {
                return new VisitaDA().ListarSugerenciasEstilo(idRecetas);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public ResultadoOperacionBE AsignarEstiloReceta(int idRecetas, string estilo, string estiloPropio, string usuario)
        {
            try
            {
                return new VisitaDA().AsignarEstiloReceta(idRecetas, estilo, estiloPropio, usuario);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        /// <summary>
        /// Motivos por los que aprobar <paramref name="npPrincipal"/> como NP principal de la receta requiere revisión
        /// individual (estado "Revisar" en Sincronizar NP). Lista vacía = aprobación normal.
        /// La misma regla está en SincronizarNPRecetas.cshtml (función motivosRevision); si cambia una, cambiar la otra.
        /// </summary>
        public static List<string> MotivosRevisionNP(RecetaCandidataNPBE receta, string npPrincipal)
        {
            var motivos = new List<string>();
            if (receta == null || string.IsNullOrWhiteSpace(npPrincipal)) return motivos;
            string np = npPrincipal.Trim();

            NPCandidataBE propuesta = receta.Candidatas.Find(c => c.NP == np);
            if (propuesta == null) return motivos; // el SP de guardado ya rechaza una NP que no es candidata

            // 1. La NP propuesta no programa el ítem (la ubicación) de la receta
            if (!propuesta.TieneItem)
                motivos.Add("El ítem " + receta.Item + " no figura en la NP " + np + ".");

            // 2 y 3. Se reemplaza una NP de producción real (la aprobada o la actual)
            string referencia = (receta.NPReferencia ?? "").Trim();
            bool referenciaReal = Regex.IsMatch(referencia, @"^[A-Za-z]?\d{4,5}$");
            if (referenciaReal && !string.Equals(referencia, np, StringComparison.OrdinalIgnoreCase))
            {
                bool referenciaVigente = receta.Candidatas.Exists(c => string.Equals(c.NP, referencia, StringComparison.OrdinalIgnoreCase));
                if (!referenciaVigente)
                {
                    motivos.Add("La NP " + referencia + " de la receta ya no está vigente para este estilo y combo en el ERP" +
                        (string.IsNullOrEmpty(receta.CanceladaReferencia) ? "" : " (cancelada el " + receta.CanceladaReferencia + ")") + ".");
                }

                string vProp = (propuesta.Version ?? "").Trim().ToUpperInvariant();
                string vRef = (receta.VersionReferencia ?? "").Trim().ToUpperInvariant();
                if ((vProp.StartsWith("M") || vProp.StartsWith("C")) && !vRef.StartsWith("M") && !vRef.StartsWith("C"))
                {
                    motivos.Add("Reemplaza la NP de producción " + referencia + " por una " +
                        (vProp.StartsWith("M") ? "muestra" : "contramuestra") + " (" + np + ", " + propuesta.PrendasCombo + " prendas).");
                }
            }
            return motivos;
        }

        /// <summary>
        /// Valida en el servidor una aprobación de Sincronizar NP: consulta las candidatas actuales de la receta y
        /// devuelve los motivos de revisión (vacío si se puede aprobar sin confirmación).
        /// </summary>
        public List<string> MotivosRevisionAprobacionNP(int idRecetas, string npPrincipal)
        {
            RecetaCandidataNPBE receta = new VisitaDA().ObtenerCandidatasNPReceta(idRecetas);
            return MotivosRevisionNP(receta, npPrincipal);
        }

        public ResultadoOperacionBE ActualizarNPPrendasReceta(int idRecetas, string np, string usuario)
        {
            try
            {
                return new VisitaDA().ActualizarNPPrendasReceta(idRecetas, np, usuario);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public ResultadoOperacionBE GuardarGrupoNPReceta(int idRecetas, string npPrincipal, IEnumerable<string> secundarias, string usuario)
        {
            try
            {
                return new VisitaDA().GuardarGrupoNPReceta(idRecetas, npPrincipal, secundarias, usuario);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public Dictionary<int, List<NPGrupoBE>> ObtenerGruposNPRecetas(IEnumerable<int> idsRecetas)
        {
            try
            {
                return new VisitaDA().ObtenerGruposNPRecetas(idsRecetas);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }

        public List<UsuarioBE> ListarUsuariosRoles()
        {
            try
            {
                return new VisitaDA().ListarUsuariosRoles();
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }
        public bool ActualizarRol(int idUsuario, int idRol)
        {
            try
            {
                return new VisitaDA().ActualizarRol(idUsuario, idRol);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }
        // 08/05/2026 - CMendez: Búsqueda por Item
        public ItemDatoCompletoBE BuscarDatosPorItem(string item)
        {
            try
            {
                return new VisitaDA().BuscarDatosPorItem(item);
            }
            catch (Exception ex)
            {
                throw ex;
            }
        }
        #endregion

    }
}