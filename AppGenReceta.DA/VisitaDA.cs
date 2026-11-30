using AppGenReceta.BE;
//Agregado Sharepoint
//using Microsoft.SharePoint.Client;
//using Microsoft.SqlServer.Server;
using System;
using System.Collections;
using System.Collections.Generic;
using System.Configuration;
//Agregado diciembre 2025
using System.Data;
using System.Data.SqlClient;
using System.Globalization;
using System.IO;
using System.Linq;
//using System.Net;
//using System.Runtime.InteropServices;
using System.Security;
using System.Text;
//using static System.Net.Mime.MediaTypeNames;
//Paralistar la impresora
using System.Xml.Serialization;
using System.Xml;

namespace AppGenReceta.DA
{
    public class VisitaDA
    {
        private String ConnectionString = ConfigurationManager.ConnectionStrings["AppGenReceta_SQL"].ConnectionString;
        private String ConnectionStringPrueba = ConfigurationManager.ConnectionStrings["AppGenReceta_SQL_Prueba"].ConnectionString;

        static string urlPlatLibroRec = ConfigurationManager.AppSettings["URLSitioWeb"];
        static string usr = ConfigurationManager.AppSettings["UsuarioSitioWeb"];
        static string pwd = ConfigurationManager.AppSettings["ClaveSitioWeb"];
        static string urlRutaAdjuntos = ConfigurationManager.AppSettings["URLRutaAdjuntos"];
        //static string nombreImpresoraSeleccionada = "ZDesigner ZM400 200 dpi (ZPL) en pc011521"; //"Microsoft Print To PDF";//"Generic / Text Only";// //"Microsoft Print To PDF";//"Microsoft XPS Document Writer";//"ZDesigner ZM400 200 dpi (ZPL) en pc011521";
        //Imprime con ambas impresoras
               
        #region Formatear Fecha

        public string FormatoHora(String pHora)
        {
            string getHora = "";
            switch (pHora)
            {
                case "8:00AM":
                    getHora = "08:00";
                    break;
                case "8:30AM":
                    getHora = "08:30";
                    break;
                case "9:00AM":
                    getHora = "09:00";
                    break;
                case "9:30AM":
                    getHora = "09:30";
                    break;
                case "08:00AM":
                    getHora = "08:00";
                    break;
                case "08:30AM":
                    getHora = "08:30";
                    break;
                case "09:00AM":
                    getHora = "09:00";
                    break;
                case "09:30AM":
                    getHora = "09:30";
                    break;
                case "10:00AM":
                    getHora = "10:00";
                    break;
                case "10:30AM":
                    getHora = "10:30";
                    break;
                case "11:00AM":
                    getHora = "11:00";
                    break;
                case "11:30AM":
                    getHora = "11:30";
                    break;
                case "12:00PM":
                    getHora = "12:00";
                    break;
                case "12:30PM":
                    getHora = "12:30";
                    break;
                case "1:00PM":
                    getHora = "13:00";
                    break;
                case "1:30PM":
                    getHora = "13:30";
                    break;
                case "2:00PM":
                    getHora = "14:00";
                    break;
                case "2:30PM":
                    getHora = "14:30";
                    break;
                case "3:00PM":
                    getHora = "15:00";
                    break;
                case "3:30PM":
                    getHora = "15:30";
                    break;
                case "4:00PM":
                    getHora = "16:00";
                    break;
                case "4:30PM":
                    getHora = "16:30";
                    break;
                case "5:00PM":
                    getHora = "17:00";
                    break;
                case "5:30PM":
                    getHora = "17:30";
                    break;
                default:
                    getHora = pHora;
                    break;
            }
            return getHora;
        }

        public int IndicaFormato(String pFecha)
        {
            int intFormato = 0;
            int cantdigitos = 0;
            int i = 0;
            string letra;
            cantdigitos = pFecha.Length;
            while (i <= cantdigitos)
            {
                letra = pFecha.Substring(i, 1);
                if (letra == "-" || letra == "/")
                {
                    intFormato = i;
                    i = cantdigitos;
                }
                i++;
            }
            return intFormato;
        }

        public DateTime DevolverFormatoFecha(String pFecha)
        {
            DateTime dtfecha = Convert.ToDateTime("1990-01-01");
            string sdia, smes, sanio, getFecha;
            int cantdigitos = 0, pindicador = 0;
            cantdigitos = pFecha.Length;
            if (cantdigitos == 10)
            {
                pindicador = IndicaFormato(pFecha);
                if (pindicador == 2)
                {
                    sdia = pFecha.Substring(0, 2);   //"28/12/2024"
                    smes = pFecha.Substring(3, 2);   //"28/12/2024"
                    sanio = pFecha.Substring(6, 4);  //"28/12/2024"
                    getFecha = string.Concat(sanio + "-" + smes + "-" + sdia); //"2024-12-28"
                    dtfecha = Convert.ToDateTime(getFecha);
                }
                else if (pindicador == 4)
                {
                    dtfecha = Convert.ToDateTime(pFecha);                      //"2024-12-28"
                }
            }
            return dtfecha;
        }

        #endregion

        #region SQlServer_RFID
       
        // Métodos auxiliares para no repetir código (Refactorización)
        private void ConfigurarLH(StringBuilder sb, string coordenadas)
        {
            sb.AppendLine($"   ^LH{coordenadas}^FS");
        }

        #endregion


        #region SQlServer_Receta

        public List<NPBE> ListarNPS()
        {
            NPBE item;
            List<NPBE> lista = new List<NPBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    SqlCommand cmd = new SqlCommand("dbo.SP_LISTAR_NPS", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.CommandTimeout = 600;

                    cnx.Open();
                    IDataReader dr = cmd.ExecuteReader();
                    item = null;
                    while (dr.Read())
                    {
                        item = new NPBE();
                        if (!dr.IsDBNull(dr.GetOrdinal("NP")))
                        {
                            item.NP = dr.GetString(dr.GetOrdinal("NP"));
                        }
                        lista.Add(item);
                    }
                    cnx.Close();
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return lista;
        }

        //ListarEstilo
        public List<NPBE> ListarCliente()
        {
            NPBE item;
            List<NPBE> lista = new List<NPBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    SqlCommand cmd = new SqlCommand("dbo.SP_LISTAR_CLIENTES", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.CommandTimeout = 600;

                    cnx.Open();
                    IDataReader dr = cmd.ExecuteReader();
                    item = null;
                    while (dr.Read())
                    {
                        item = new NPBE();
                        if (!dr.IsDBNull(dr.GetOrdinal("Cliente")))
                        {
                            item.Cliente = dr.GetString(dr.GetOrdinal("Cliente"));
                        }
                        lista.Add(item);
                    }
                    cnx.Close();
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return lista;
        }

        //SP_LISTAR_DATOS_POR_NP
        public List<NPBE> ListarDatosPorCadaNP()
        {
            NPBE item;
            List<NPBE> lista = new List<NPBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    SqlCommand cmd = new SqlCommand("dbo.SP_LISTAR_DATOS_POR_NP", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.CommandTimeout = 600;

                    cnx.Open();
                    IDataReader dr = cmd.ExecuteReader();
                    item = null;
                    while (dr.Read())
                    {
                        item = new NPBE();
                        if (!dr.IsDBNull(dr.GetOrdinal("Cliente")))
                        {
                            item.Cliente = dr.GetString(dr.GetOrdinal("Cliente"));
                        }
                        if (!dr.IsDBNull(dr.GetOrdinal("Estilo")))
                        {
                            item.Estilo = dr.GetString(dr.GetOrdinal("Estilo"));
                        }
                        if (!dr.IsDBNull(dr.GetOrdinal("NP")))
                        {
                            item.NP = dr.GetString(dr.GetOrdinal("NP"));
                        }
                        if (!dr.IsDBNull(dr.GetOrdinal("COMBO")))
                        {
                            item.Combo = dr.GetString(dr.GetOrdinal("COMBO"));
                        }
                        if (!dr.IsDBNull(dr.GetOrdinal("PrendasReq")))
                        {
                            item.PrendasReq = dr.GetInt32(dr.GetOrdinal("PrendasReq"));
                        }
                        if (!dr.IsDBNull(dr.GetOrdinal("ListaItems")))
                        {
                            item.ListaItems = dr.GetString(dr.GetOrdinal("ListaItems"));
                        }
                        lista.Add(item);
                    }
                    cnx.Close();
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return lista;
        }

        public List<RecetaInsumoBE>  ListarInsumos()
        {
            List<RecetaInsumoBE> lista = new List<RecetaInsumoBE>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("SP_LISTAR_INSUMOS", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(new RecetaInsumoBE
                        {
                            CodigoInsumo = dr["Codigo"].ToString(),
                            Descripcion = dr["Descripcion"].ToString(),
                            Unid_Med = dr["Unid_Med"].ToString(),
                            Stock = dr["Stock"].ToString()
                        });
                    }
                }
            }
            return lista;
        }

        public List<string> ListarTecnicas(string cliente, string temporada, string estilo, string item)
        {
            List<string> lista = new List<string>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("SP_LISTAR_TECNICAS", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@Cliente", cliente);
                cmd.Parameters.AddWithValue("@Temporada", temporada);
                cmd.Parameters.AddWithValue("@Estilo", estilo);
                cmd.Parameters.AddWithValue("@Item", item);
                cmd.CommandType = CommandType.StoredProcedure;
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(dr["NombreTecnica"].ToString());
                    }
                }
            }
            return lista;
        }

        public bool RegistrarRecetaAnidada(VisitaBE entidad, string usuario)
        {
            // Convertimos la lista de colores/insumos a un String XML para el SP
            string xmlData = SerializarRecetaAXml(entidad);

            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("SP_GUARDAR_RECETA_COMPLETA", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@usuario", usuario);
                cmd.Parameters.AddWithValue("@XmlData", xmlData);
                cnx.Open();
                using (SqlCommand cmdSet = new SqlCommand("SET ARITHABORT ON;", cnx)) { cmdSet.ExecuteNonQuery(); }

                object res = cmd.ExecuteScalar();
                return res != null && Convert.ToInt32(res) > 0;
            }
        }

        public bool ActualizarRecetaCompleta(VisitaBE entidad)
        {
            bool rpta;
            try
            {
                // 1. Serializar el objeto VisitaBE a XML
                XmlSerializer serializer = new XmlSerializer(typeof(VisitaBE));
                string xmlString = "";
                using (var sww = new StringWriter())
                {
                    using (XmlWriter writer = XmlWriter.Create(sww))
                    {
                        serializer.Serialize(writer, entidad);
                        xmlString = sww.ToString();
                    }
                }

                // 2. Enviar a la Base de Datos
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // El SP debe estar preparado para recibir el XML y procesar cabecera/detalle
                    SqlCommand cmd = new SqlCommand("dbo.USP_ACTUALIZAR_RECETA_SCTR_XML", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.CommandTimeout = 600;

                    // Enviamos el XML como un string largo o tipo XML en SQL
                    cmd.Parameters.AddWithValue("@XML_DATA", xmlString);

                    cnx.Open();
                    // Suponiendo que el SP devuelve "OK" si todo salió bien
                    object res = cmd.ExecuteScalar();
                    cnx.Close();
                    return res != null && Convert.ToInt32(res) > 0;

                }
            }
            catch (Exception)
            {
                rpta = false;
            }
            return rpta;
        }

        /// <summary>
        /// Grupo de NP aprobado y activo de una receta (AGR_RecetasNP, lo escribe Sincronizar NP).
        /// Devuelve null si la receta no tiene NP aprobada.
        /// </summary>
        public NPAprobadaRecetaBE ObtenerNPAprobadaReceta(int idRecetas)
        {
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand(@"
                    SELECT LTRIM(RTRIM(NP)) AS NP, EsPrincipal, ISNULL(PrendasCombo, 0) AS PrendasCombo
                    FROM dbo.AGR_RecetasNP
                    WHERE IdRecetas = @IdRecetas AND Activo = 1
                    ORDER BY EsPrincipal DESC, NP", cnx);
                cmd.CommandType = CommandType.Text;
                cmd.Parameters.AddWithValue("@IdRecetas", idRecetas);

                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    string principal = null;
                    int prendas = 0;
                    List<string> nps = new List<string>();
                    while (dr.Read())
                    {
                        string np = dr["NP"].ToString();
                        if (principal == null && Convert.ToBoolean(dr["EsPrincipal"])) principal = np;
                        nps.Add(np);
                        prendas += Convert.ToInt32(dr["PrendasCombo"]);
                    }
                    if (principal == null) return null;
                    return new NPAprobadaRecetaBE { NP = principal, Prendas = prendas, NPs = nps };
                }
            }
        }

        public bool EliminarVisita(int id, string comentario, string usuario)
        {
            bool respuesta = false;
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // Apuntamos al Procedimiento Almacenado que crearemos en SQL
                    SqlCommand cmd = new SqlCommand("SP_ELIMINAR_VISITA", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;

                    cmd.Parameters.AddWithValue("@IdVisita", id);
                    cmd.Parameters.AddWithValue("@Comentario", comentario ?? "");
                    cmd.Parameters.AddWithValue("@UsuarioElimina", usuario ?? "");

                    cnx.Open();
                    int filasAfectadas = cmd.ExecuteNonQuery();
                    // Validamos que haya afectado al menos 1 fila
                    respuesta = true;
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return respuesta;
        }

        public string SerializarRecetaAXml(VisitaBE entidad)
        {
            if (entidad == null) return string.Empty;

            // Configuramos para que el XML no tenga declaraciones raras al inicio
            XmlSerializer serializer = new XmlSerializer(typeof(VisitaBE));
            XmlSerializerNamespaces namespaces = new XmlSerializerNamespaces();
            namespaces.Add("", ""); // Quita prefijos innecesarios

            using (StringWriter sw = new StringWriter())
            {
                using (XmlWriter writer = XmlWriter.Create(sw, new XmlWriterSettings { OmitXmlDeclaration = true }))
                {
                    serializer.Serialize(writer, entidad, namespaces);
                    return sw.ToString(); // Esto devuelve el string XML
                }
            }
        }

        public VisitaBE ObtenerRecetaPorId(int idVisita)
        {
            VisitaBE entidad = null;
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    SqlCommand cmd = new SqlCommand("dbo.USP_VISITA_OBTENER_COMPLETO", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@ID_VISITA", idVisita);
                    cnx.Open();

                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        // 1. LEER CABECERA
                        if (dr.Read())
                        {
                            entidad = new VisitaBE();
                            entidad.NP = dr["NP"].ToString();
                            entidad.Operario = dr["Operario"].ToString();
                            entidad.Tecnica = dr["Tecnica"].ToString();
                            // entidad.Concepto = dr["Concepto"].ToString(); // <- Concepto movido a nivel Prueba
                            entidad.Ubicacion = dr["Ubicacion"].ToString();
                            entidad.Arte = dr["Arte"].ToString();
                            entidad.FechaUDP = dr["FechaUDP"].ToString();
                            entidad.Observaciones = dr["Observaciones"].ToString();

                            entidad.Temporada = dr["Temporada"].ToString();
                            entidad.Item = dr["Item"].ToString();

                            entidad.Cliente = dr["Cliente"].ToString();
                            entidad.Estilo = dr["Estilo"].ToString();
                            entidad.EstiloPropio = dr["EstiloPropio"].ToString();

                            entidad.ComboCabecera = dr["ComboCabecera"].ToString();
                            entidad.PrendasReq = dr["PrendasReq"].ToString();

                            entidad.FechaRegistro = dr["FechaRegistro"].ToString();
                            entidad.HoraRegistro = dr["HoraRegistro"].ToString();

                            entidad.UsuarioCierre = dr["UsuarioCierre"].ToString();
                            entidad.FechaCierre = dr["FechaCierre"].ToString();
                            entidad.UsuarioApertura = dr["UsuarioApertura"].ToString();
                            entidad.FechaApertura = dr["FechaApertura"].ToString();

                            entidad.Colores = new List<ColorBE>();
                            //Fin

                        }

                        // 2. LEER DETALLE (COLORES E INSUMOS)
                        if (dr.NextResult())
                        {
                            while (dr.Read())
                            {
                                string nombreColor = dr["NombreColor"].ToString();

                                // Buscar si el color ya existe en la lista para no duplicarlo
                                var color = entidad.Colores.FirstOrDefault(c => c.Nombre == nombreColor);
                                if (color == null)
                                {
                                    color = new ColorBE
                                    {
                                        IdColor = Convert.ToInt32(dr["IdColor"]),
                                        Nombre = nombreColor,
                                        Combo = dr["ComboColor"].ToString(),
                                        Insumos = new List<InsumoBE>()
                                    };
                                    entidad.Colores.Add(color);
                                }

                                // Agregar el insumo al color correspondiente
                                color.Insumos.Add(new InsumoBE
                                {
                                    IdInsumo = Convert.ToInt32(dr["IdInsumo"]),
                                    CodigoInsumo = dr["CodigoInsumo"].ToString(),
                                    Descripcion = dr["InsumoDescripcion"].ToString(),
                                    Cantidad = Convert.ToDecimal(dr["CantidadInsumo"].ToString()),
                                    ConsumoDesarrollo = Convert.ToDecimal(dr["ConsumoDesarrollo"].ToString()),
                                    //GramosUDP = dr["GramosUDP"] != DBNull.Value ? Convert.ToDouble(dr["GramosUDP"]) : 0,
                                    Pruebas = new List<PruebaUDPBE>() // Inicializar la lista
                                });

                            }
                        }

                        //// 3. NUEVO: LEER PRUEBAS (LAS COLUMNAS DINÁMICAS)
                        //if (dr.NextResult())
                        //{
                        //    while (dr.Read())
                        //    {
                        //        string NomColorPrueba = dr["NombreColor"].ToString();
                        //        string codInsumoPrueba = dr["CodigoInsumo"].ToString();

                        //        // Buscar el insumo específico dentro de la estructura ya cargada
                        //        var insumoTarget = entidad.Colores
                        //            .Where(c => c.Nombre == NomColorPrueba)
                        //            .SelectMany(c => c.Insumos)
                        //            .FirstOrDefault(i => i.CodigoInsumo == codInsumoPrueba);

                        //        if (insumoTarget != null)
                        //        {
                        //            insumoTarget.Pruebas.Add(new PruebaUDPBE
                        //            {
                        //                IdPrueba = dr["IdPrueba"] != DBNull.Value ? Convert.ToInt32(dr["IdPrueba"]) : 0,
                        //                NombrePrueba = dr["NombrePrueba"] != DBNull.Value ? dr["NombrePrueba"].ToString() : "",

                        //                // Blindaje contra nulos en números y booleanos
                        //                GramosUDP = dr["GramosUDP"] != DBNull.Value ? Convert.ToDouble(dr["GramosUDP"]) : 0.0,
                        //                EsPrincipal = dr["EsPrincipal"] != DBNull.Value ? Convert.ToBoolean(dr["EsPrincipal"]) : false
                        //            });
                        //        }

                        //    }
                        //}

                        // 3. NUEVO: LEER PRUEBAS (LAS COLUMNAS DINÁMICAS)
                        if (dr.NextResult())
                        {
                            while (dr.Read())
                            {
                                // 1. Aplicamos Trim() y ToUpper() desde el inicio
                                string NomColorPrueba = dr["NombreColor"] != DBNull.Value ? dr["NombreColor"].ToString().Trim().ToUpper() : "";
                                string codInsumoPrueba = dr["CodigoInsumo"] != DBNull.Value ? dr["CodigoInsumo"].ToString().Trim().ToUpper() : "";

                                // 2. Buscamos ignorando espacios y mayúsculas/minúsculas
                                var insumoTarget = entidad.Colores
                                    .Where(c => c.Nombre != null && c.Nombre.Trim().ToUpper() == NomColorPrueba)
                                    .SelectMany(c => c.Insumos)
                                    .FirstOrDefault(i => i.CodigoInsumo != null && i.CodigoInsumo.Trim().ToUpper() == codInsumoPrueba);

                                if (insumoTarget != null)
                                {
                                    // Opcional: Para estar 100% seguros de que la lista existe antes de agregar
                                    if (insumoTarget.Pruebas == null)
                                    {
                                        insumoTarget.Pruebas = new List<PruebaUDPBE>();
                                    }

                                    insumoTarget.Pruebas.Add(new PruebaUDPBE
                                    {
                                        IdPrueba = dr["IdPrueba"] != DBNull.Value ? Convert.ToInt32(dr["IdPrueba"]) : 0,
                                        NombrePrueba = dr["NombrePrueba"] != DBNull.Value ? dr["NombrePrueba"].ToString().Trim() : "",
                                        GramosUDP = dr["GramosUDP"] != DBNull.Value ? Convert.ToDouble(dr["GramosUDP"]) : 0.0,
                                        EsPrincipal = dr["EsPrincipal"] != DBNull.Value ? Convert.ToBoolean(dr["EsPrincipal"]) : false
                                    });
                                }
                            }
                        }
                    }
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return entidad;
        }

        public List<VisitaBE> ListarRecetasGeneradas(string fechaInicio, string fechaFin)
        {
            List<VisitaBE> lista = new List<VisitaBE>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                // Procedimiento que hace un SELECT a tu tabla Visita
                SqlCommand cmd = new SqlCommand("dbo.SP_VISITA_LISTAR_MANTENIMIENTO", cnx);
                cmd.CommandType = CommandType.StoredProcedure;

                // Las fechas ya vienen calculadas desde el Controlador (por defecto 3 meses o las enviadas por la UI)
                cmd.Parameters.AddWithValue("@FechaInicio", fechaInicio ?? (object)DBNull.Value);
                cmd.Parameters.AddWithValue("@FechaFin", fechaFin ?? (object)DBNull.Value);

                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(MapearRecetaMantenimiento(dr));
                    }
                }
            }
            return lista;
        }

        /// <summary>
        /// Una página del listado de Mantenimiento de Recetas (SP AGR_SP_ListarRecetasMantenimientoPag).
        /// Sin texto filtra por rango de fechas; con texto busca en todo el historial e ignora las fechas.
        /// El texto se separa en hasta 5 palabras: cada una debe aparecer en alguna parte de la receta,
        /// sin distinguir mayúsculas ni tildes. El SP devuelve el total y ajusta la página al rango válido.
        /// </summary>
        public PaginaRecetasBE ListarRecetasMantenimientoPaginado(string fechaInicio, string fechaFin, string texto, int pagina, int tamPagina)
        {
            var resultado = new PaginaRecetasBE { Items = new List<VisitaBE>(), Pagina = 1, TamPagina = tamPagina };
            string[] palabras = (texto ?? "").Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries);

            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.AGR_SP_ListarRecetasMantenimientoPag", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@FechaInicio", fechaInicio ?? (object)DBNull.Value);
                cmd.Parameters.AddWithValue("@FechaFin", fechaFin ?? (object)DBNull.Value);

                for (int i = 0; i < 5; i++)
                {
                    object valor = DBNull.Value;
                    if (i < palabras.Length)
                    {
                        string p = palabras[i].Length > 100 ? palabras[i].Substring(0, 100) : palabras[i];
                        // Escapar los comodines de LIKE para que se busquen como texto literal
                        valor = p.Replace("[", "[[]").Replace("%", "[%]").Replace("_", "[_]");
                    }
                    cmd.Parameters.AddWithValue("@T" + (i + 1), valor);
                }

                cmd.Parameters.AddWithValue("@Pagina", pagina);
                cmd.Parameters.AddWithValue("@TamPagina", tamPagina);

                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    // Resultado 1: total y página real
                    if (dr.Read())
                    {
                        resultado.Total = Convert.ToInt32(dr["Total"]);
                        resultado.Pagina = Convert.ToInt32(dr["Pagina"]);
                    }
                    // Resultado 2: filas de la página
                    if (dr.NextResult())
                    {
                        while (dr.Read())
                        {
                            resultado.Items.Add(MapearRecetaMantenimiento(dr));
                        }
                    }
                }
            }
            return resultado;
        }

        private static VisitaBE MapearRecetaMantenimiento(SqlDataReader dr)
        {
            return new VisitaBE
            {
                hdnIdVisita = Convert.ToInt32(dr["Dato"].ToString()),
                Dato = dr["Dato"].ToString(), // ID de la Visita

                Cliente = dr["Cliente"].ToString(),
                Temporada = dr["Temporada"].ToString(),
                Estilo = dr["Estilo"].ToString(),
                EstiloPropio = dr["EstiloPropio"].ToString(),
                ComboCabecera = dr["ComboCabecera"].ToString(),
                Item = dr["Item"].ToString(),
                // Concepto = dr["Concepto"].ToString(), // <- Desvinculado de cabecera
                Operario = dr["OperarioUDP"].ToString(),
                Tecnica = dr["Tecnica"].ToString(),
                Ubicacion = dr["Ubicacion"].ToString(),
                FechaUDP = dr["FechaUDP"].ToString(), // "DD/MM/YYYY"
                FechaRegistro = dr["FechaRegistro"].ToString(),
                HoraRegistro = dr["HoraRegistro"].ToString(),
                NP = dr["NP"].ToString()
            };
        }

        // En VisitaDA.cs
        public bool ActualizarEstadoAuditoria(int idVisita, string usuario, bool cerrar, string comentario)
        {
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // USP_ActualizarEstadoVisita debe manejar la lógica de:
                    // IF @cerrar = 1 UPDATE SET UsuarioCierre = @usuario, FechaCierre = GETDATE()...
                    SqlCommand cmd = new SqlCommand("dbo.USP_ActualizarEstadoVisita", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@IdVisita", idVisita);
                    cmd.Parameters.AddWithValue("@Usuario", usuario);
                    if (cerrar)
                        cmd.Parameters.AddWithValue("@Accion", 1);
                    else
                        cmd.Parameters.AddWithValue("@Accion", 0);
                    cmd.Parameters.AddWithValue("@Comentario", comentario);
                    cnx.Open();
                    int filas = cmd.ExecuteNonQuery();
                    //return filas > 0;
                    return true;
                }
            }
            catch (Exception ex) { throw ex; }
        }

        /// <summary>
        /// Colores de la receta que tienen pruebas con gramos pero ninguna marcada como envío a producción
        /// (EsPrincipal). Sin esa marca, la fórmula creada desde la receta queda con cantidades en 0.
        /// </summary>
        public List<string> ListarColoresSinPruebaPrincipal(int idRecetas)
        {
            List<string> colores = new List<string>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                string sql = @"
                    SELECT P.NombreColor
                    FROM dbo.AGR_Insumos_Prueba P
                    WHERE P.IdRecetas = @IdRecetas
                    GROUP BY P.NombreColor
                    HAVING SUM(P.GramosUDP) > 0
                       AND MAX(CAST(P.EsPrincipal AS INT)) = 0
                    ORDER BY P.NombreColor;";
                using (SqlCommand cmd = new SqlCommand(sql, cnx))
                {
                    cmd.Parameters.AddWithValue("@IdRecetas", idRecetas);
                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            colores.Add(dr["NombreColor"].ToString().Trim());
                        }
                    }
                }
            }
            return colores;
        }


        // 1. Listar Conceptos desde la base de datos
        public List<string> ListarConceptos()
        {
            List<string> lista = new List<string>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.SP_LISTAR_CONCEPTOS", cnx); // Crear este SP en SQL
                cmd.CommandType = CommandType.StoredProcedure;
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(dr["Concepto"].ToString());
                    }
                }
            }
            return lista;
        }

        // 1.5 Listar Conceptos desde la base de datos
        public List<string> ListarConceptosPendientes(string cliente, string temporada, string estilo, string item)
        {
            List<string> lista = new List<string>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // El procedimiento debe devolver conceptos que NO estén en la tabla Visita para esos filtros
                    SqlCommand cmd = new SqlCommand("dbo.SP_ListarConceptosPendientes", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@Cliente", cliente);
                    cmd.Parameters.AddWithValue("@Temporada", temporada);
                    cmd.Parameters.AddWithValue("@Estilo", estilo);
                    cmd.Parameters.AddWithValue("@Item", item);

                    cnx.Open();
                    using (IDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            lista.Add(dr["Concepto"].ToString());
                        }
                    }
                }
            }
            catch (Exception ex) { throw ex; }
            return lista;
        }

        public List<string> ListarUbicacionPendientes(string cliente, string temporada, string estilo, string item)
        {
            List<string> lista = new List<string>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // El procedimiento debe devolver conceptos que NO estén en la tabla Visita para esos filtros
                    SqlCommand cmd = new SqlCommand("dbo.SP_ListarubicacionesPendientes", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@Cliente", cliente);
                    cmd.Parameters.AddWithValue("@Temporada", temporada);
                    cmd.Parameters.AddWithValue("@Estilo", estilo);
                    cmd.Parameters.AddWithValue("@Item", item);

                    cnx.Open();
                    using (IDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            lista.Add(dr["Ubicacion"].ToString());
                        }
                    }
                }
            }
            catch (Exception ex) { throw ex; }
            return lista;
        }

        // 1.5 Listar Conceptos desde la base de datos
        public List<string> ListarCombosPorEstilo(string cliente, string temporada, string estilo)
        {
            List<string> lista = new List<string>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // El procedimiento debe devolver conceptos que NO estén en la tabla Visita para esos filtros
                    SqlCommand cmd = new SqlCommand("dbo.SP_ListarCombosPorEstilo", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@Cliente", cliente);
                    cmd.Parameters.AddWithValue("@Temporada", temporada);
                    cmd.Parameters.AddWithValue("@Estilo", estilo);

                    cnx.Open();
                    using (IDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            lista.Add(dr["combo"].ToString());
                        }
                    }
                }
            }
            catch (Exception ex) { throw ex; }
            return lista;
        }

        // Método para listar Items
        //Listar Items
        public List<ItemBE> ListarItems(string cliente, string temporada, string estiloPropio)
        {
            List<ItemBE> lstItems = new List<ItemBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // Reemplaza "SP_LISTAR_ITEMS" por el nombre de tu SP en SQL Server
                    SqlCommand cmd = new SqlCommand("SP_LISTAR_ITEMS", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@Cliente", cliente ?? "");
                    cmd.Parameters.AddWithValue("@Temporada", temporada ?? "");
                    cmd.Parameters.AddWithValue("@EstiloPropio", estiloPropio ?? "");

                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            ItemBE obj = new ItemBE();
                            obj.CodItem = dr.IsDBNull(dr.GetOrdinal("CodItem")) ? "" : dr.GetString(dr.GetOrdinal("CodItem"));
                            //obj.NombreItem = dr.IsDBNull(dr.GetOrdinal("NombreItem")) ? "" : dr.GetString(dr.GetOrdinal("NombreItem"));

                            // 13/05/2026 - CMendez: Mapear Ubicacion y NombreTecnica para autocompletado en modo INVERSO
                            try { obj.Ubicacion = dr.IsDBNull(dr.GetOrdinal("Ubicacion")) ? "" : dr.GetString(dr.GetOrdinal("Ubicacion")).Trim(); } catch { obj.Ubicacion = ""; }
                            try { obj.NombreTecnica = dr.IsDBNull(dr.GetOrdinal("NombreTecnica")) ? "" : dr.GetString(dr.GetOrdinal("NombreTecnica")).Trim(); } catch { obj.NombreTecnica = ""; }

                            lstItems.Add(obj);
                        }
                    }
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return lstItems;
        }

        //Listar Estilos propios y Estilos cliente
        // Método para listar Estilos (Relación 1 a 1)
        public List<EstiloBE> ListarEstilos(string cliente, string temporada)
        {
            List<EstiloBE> lstEstilos = new List<EstiloBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // Reemplaza "SP_LISTAR_ESTILOS" por el nombre de tu SP en SQL Server
                    SqlCommand cmd = new SqlCommand("SP_LISTAR_ESTILOS_CLIE_PROP", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@Cliente", cliente ?? "");
                    cmd.Parameters.AddWithValue("@Temporada", temporada ?? "");

                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            EstiloBE obj = new EstiloBE();
                            // Estilo Cliente
                            obj.CodEstiloCliente = dr.IsDBNull(dr.GetOrdinal("CodEstiloCliente")) ? "" : dr.GetString(dr.GetOrdinal("CodEstiloCliente"));
                            //obj.NombreEstiloCliente = dr.IsDBNull(dr.GetOrdinal("NombreEstiloCliente")) ? "" : dr.GetString(dr.GetOrdinal("NombreEstiloCliente"));
                            // Estilo Propio equivalente
                            obj.CodEstiloPropio = dr.IsDBNull(dr.GetOrdinal("CodEstiloPropio")) ? "" : dr.GetString(dr.GetOrdinal("CodEstiloPropio"));
                            //obj.NombreEstiloPropio = dr.IsDBNull(dr.GetOrdinal("NombreEstiloPropio")) ? "" : dr.GetString(dr.GetOrdinal("NombreEstiloPropio"));

                            lstEstilos.Add(obj);

                        }
                    }
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return lstEstilos;
        }

        // 2. Listar Estilos filtrados por Cliente y Temporada
        //public List<string> ListarEstilosPorClienteTemporada(string cliente, string temporada)
        //{
        //    List<string> lstEstilos = new List<string>();
        //    using (SqlConnection cnx = new SqlConnection(ConnectionString))
        //    {
        //        SqlCommand cmd = new SqlCommand("dbo.SP_ListarEstilosPorClienteTemporada", cnx);
        //        cmd.CommandType = CommandType.StoredProcedure;
        //        cmd.Parameters.AddWithValue("@Cliente", string.IsNullOrEmpty(cliente) ? "" : cliente);
        //        cmd.Parameters.AddWithValue("@Temporada", string.IsNullOrEmpty(temporada) ? "" : temporada);
        //        cnx.Open();
        //        IDataReader dr = cmd.ExecuteReader();
        //        while (dr.Read())
        //        {
        //            if (!dr.IsDBNull(0)) lstEstilos.Add(dr.GetString(0));
        //        }
        //        cnx.Close();
        //    }
        //    return lstEstilos;
        //}

        // 3. Listar Items filtrados por Cliente y Temporada
        public List<string> ListarItemsPorClienteTemporada(string cliente, string temporada)
        {
            List<string> lstItems = new List<string>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.SP_ListarItemsPorClienteTemporada", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@Cliente", string.IsNullOrEmpty(cliente) ? "" : cliente);
                cmd.Parameters.AddWithValue("@Temporada", string.IsNullOrEmpty(temporada) ? "" : temporada);
                cnx.Open();
                IDataReader dr = cmd.ExecuteReader();
                while (dr.Read())
                {
                    if (!dr.IsDBNull(0)) lstItems.Add(dr.GetString(0));
                }
                cnx.Close();
            }
            return lstItems;
        }

        public List<string> ListarTemporadaPorCliente(string cliente)
        {
            List<string> lstItems = new List<string>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.ListarTemporadasPorCliente", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@Cliente", string.IsNullOrEmpty(cliente) ? "" : cliente);
                cnx.Open();
                IDataReader dr = cmd.ExecuteReader();
                while (dr.Read())
                {
                    // Concatenamos el Código y la Descripción para mostrarlo al usuario
                    if (!dr.IsDBNull(0)) lstItems.Add(dr.GetString(0));
                }
                cnx.Close();
            }
            return lstItems;
        }

        /// <summary>
        /// Recetas con las NP candidatas del ERP (mismo Estilo Propio y Combo), para comparar y aprobar.
        /// </summary>
        public List<RecetaCandidataNPBE> ListarCandidatasNPRecetas(DateTime? fechaInicio, DateTime? fechaFin)
        {
            return LeerCandidatasNP(fechaInicio, fechaFin, null);
        }

        /// <summary>
        /// Candidatas de una sola receta (para validar en el servidor una aprobación de Sincronizar NP).
        /// </summary>
        public RecetaCandidataNPBE ObtenerCandidatasNPReceta(int idRecetas)
        {
            List<RecetaCandidataNPBE> lista = LeerCandidatasNP(null, null, idRecetas);
            return lista.Count > 0 ? lista[0] : null;
        }

        private List<RecetaCandidataNPBE> LeerCandidatasNP(DateTime? fechaInicio, DateTime? fechaFin, int? idRecetas)
        {
            var recetas = new List<RecetaCandidataNPBE>();
            var indice = new Dictionary<int, RecetaCandidataNPBE>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.AGR_SP_CandidatasNPReceta", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.CommandTimeout = 120;
                cmd.Parameters.AddWithValue("@FechaInicio", fechaInicio.HasValue ? (object)fechaInicio.Value : DBNull.Value);
                cmd.Parameters.AddWithValue("@FechaFin", fechaFin.HasValue ? (object)fechaFin.Value : DBNull.Value);
                if (idRecetas.HasValue) cmd.Parameters.AddWithValue("@IdRecetas", idRecetas.Value);

                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    // Columnas nuevas del SP: se toleran versiones anteriores hasta que se vuelva a ejecutar el script
                    var columnas = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    for (int i = 0; i < dr.FieldCount; i++) columnas.Add(dr.GetName(i));
                    bool tieneVersion = columnas.Contains("Version");
                    bool tieneGrupo = columnas.Contains("EnGrupo");
                    bool tieneReferencia = columnas.Contains("NPReferencia"); // Scripts_SQL/Sincronizar_NP_Revision.sql

                    while (dr.Read())
                    {
                        int id = Convert.ToInt32(dr["IdRecetas"]);
                        RecetaCandidataNPBE receta;
                        if (!indice.TryGetValue(id, out receta))
                        {
                            receta = new RecetaCandidataNPBE
                            {
                                IdRecetas = id,
                                NP = dr["NP"].ToString().Trim(),
                                Prendas = dr["Prendas"].ToString().Trim(),
                                Cliente = dr["Cliente"].ToString(),
                                Temporada = dr["Temporada"].ToString(),
                                Estilo = dr["Estilo"].ToString(),
                                EstiloPropio = dr["EstiloPropio"].ToString(),
                                Combo = dr["Combo"].ToString(),
                                Item = dr["Item"].ToString(),
                                FechaRegistro = dr["FechaRegistro"] != DBNull.Value ? Convert.ToDateTime(dr["FechaRegistro"]).ToString("dd/MM/yyyy") : "",
                                Cerrada = dr["Cerrada"] != DBNull.Value && Convert.ToBoolean(dr["Cerrada"]),
                                // Sin el script nuevo, la referencia es la NP actual de la receta y no se conoce su estado en el ERP
                                NPReferencia = tieneReferencia && dr["NPReferencia"] != DBNull.Value ? dr["NPReferencia"].ToString().Trim() : dr["NP"].ToString().Trim(),
                                VersionReferencia = tieneReferencia && dr["VersionReferencia"] != DBNull.Value ? dr["VersionReferencia"].ToString().Trim() : "",
                                CanceladaReferencia = tieneReferencia && dr["CanceladaReferencia"] != DBNull.Value ? Convert.ToDateTime(dr["CanceladaReferencia"]).ToString("dd/MM/yyyy") : "",
                                ExisteReferencia = tieneReferencia && dr["ExisteReferencia"] != DBNull.Value && Convert.ToBoolean(dr["ExisteReferencia"])
                            };
                            indice.Add(id, receta);
                            recetas.Add(receta);
                        }

                        if (dr["NPCandidata"] != DBNull.Value)
                        {
                            string np = dr["NPCandidata"].ToString().Trim();
                            if (!receta.Candidatas.Exists(c => c.NP == np))
                            {
                                receta.Candidatas.Add(new NPCandidataBE
                                {
                                    NP = np,
                                    // Tolera la versión anterior del SP (sin columna Version) hasta que se vuelva a ejecutar el script
                                    Version = tieneVersion && dr["Version"] != DBNull.Value ? dr["Version"].ToString() : "",
                                    PrendasCombo = dr["PrendasCombo"] != DBNull.Value ? Convert.ToInt32(dr["PrendasCombo"]) : 0,
                                    PrendasTotalNP = dr["PrendasTotalNP"] != DBNull.Value ? Convert.ToDecimal(dr["PrendasTotalNP"]) : 0,
                                    FechaNP = dr["FechaNP"] != DBNull.Value ? Convert.ToDateTime(dr["FechaNP"]).ToString("dd/MM/yyyy") : "",
                                    TieneItem = dr["TieneItem"] != DBNull.Value && Convert.ToBoolean(dr["TieneItem"]),
                                    EnGrupo = tieneGrupo && dr["EnGrupo"] != DBNull.Value && Convert.ToBoolean(dr["EnGrupo"]),
                                    EsPrincipalGrupo = tieneGrupo && dr["EsPrincipalGrupo"] != DBNull.Value && Convert.ToBoolean(dr["EsPrincipalGrupo"]),
                                    FormulaPropia = tieneGrupo && dr["FormulaPropia"] != DBNull.Value ? (int?)Convert.ToInt32(dr["FormulaPropia"]) : null
                                });
                            }
                        }
                    }
                }
            }
            return recetas;
        }

        /// <summary>
        /// Estilos candidatos del ERP para una receta sin estilo, ordenados por coincidencia de combo y temporada.
        /// </summary>
        public List<SugerenciaEstiloBE> ListarSugerenciasEstilo(int idRecetas)
        {
            var lista = new List<SugerenciaEstiloBE>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.AGR_SP_SugerirEstiloReceta", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@IdRecetas", idRecetas);

                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(new SugerenciaEstiloBE
                        {
                            CodEstiloCliente = dr["CodEstiloCliente"].ToString(),
                            CodEstiloPropio = dr["CodEstiloPropio"].ToString(),
                            Origen = dr["Origen"].ToString(),
                            CoincideCombo = Convert.ToBoolean(dr["CoincideCombo"]),
                            CoincideTemporada = Convert.ToBoolean(dr["CoincideTemporada"]),
                            CoincideCliente = Convert.ToBoolean(dr["CoincideCliente"]),
                            Puntaje = Convert.ToInt32(dr["Puntaje"]),
                            Confianza = dr["Confianza"].ToString()
                        });
                    }
                }
            }
            return lista;
        }

        /// <summary>
        /// Asigna Estilo y EstiloPropio a una receta que no los tiene. El SP valida que la receta esté abierta
        /// y sin estilo, y que el par exista en el ERP.
        /// </summary>
        public ResultadoOperacionBE AsignarEstiloReceta(int idRecetas, string estilo, string estiloPropio, string usuario)
        {
            var resultado = new ResultadoOperacionBE { Exito = false, Mensaje = "No se pudo asignar el estilo." };
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.AGR_SP_AsignarEstiloReceta", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@IdRecetas", idRecetas);
                cmd.Parameters.AddWithValue("@Estilo", estilo ?? "");
                cmd.Parameters.AddWithValue("@EstiloPropio", estiloPropio ?? "");
                cmd.Parameters.AddWithValue("@Usuario", usuario ?? "");

                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    if (dr.Read())
                    {
                        resultado.Exito = Convert.ToInt32(dr["Resultado"]) > 0;
                        resultado.Mensaje = dr["Mensaje"].ToString();
                    }
                }
            }
            return resultado;
        }

        /// <summary>
        /// Aprueba la NP de una receta. El SP valida la NP contra el ERP y recalcula las prendas del combo.
        /// </summary>
        public ResultadoOperacionBE ActualizarNPPrendasReceta(int idRecetas, string np, string usuario)
        {
            var resultado = new ResultadoOperacionBE { Exito = false, Mensaje = "No se pudo actualizar la receta." };
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.AGR_SP_ActualizarNPPrendasReceta", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@IdRecetas", idRecetas);
                cmd.Parameters.AddWithValue("@NP", np ?? "");
                cmd.Parameters.AddWithValue("@Usuario", usuario ?? "");

                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    if (dr.Read())
                    {
                        resultado.Exito = Convert.ToInt32(dr["Resultado"]) > 0;
                        resultado.Mensaje = dr["Mensaje"].ToString();
                        resultado.Valor = dr["Prendas"] != DBNull.Value ? dr["Prendas"].ToString() : null;
                    }
                }
            }
            return resultado;
        }

        /// <summary>
        /// Guarda el grupo de NP de una receta (principal + secundarias). El SP valida contra el ERP,
        /// rechaza secundarias con fórmula propia y deja en la receta la principal y la suma de prendas.
        /// </summary>
        public ResultadoOperacionBE GuardarGrupoNPReceta(int idRecetas, string npPrincipal, IEnumerable<string> secundarias, string usuario)
        {
            var resultado = new ResultadoOperacionBE { Exito = false, Mensaje = "No se pudo guardar el grupo." };
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.AGR_SP_GuardarGrupoNPReceta", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@IdRecetas", idRecetas);
                cmd.Parameters.AddWithValue("@NPPrincipal", npPrincipal ?? "");
                cmd.Parameters.AddWithValue("@NPsSecundarias", secundarias != null ? string.Join(",", secundarias) : "");
                cmd.Parameters.AddWithValue("@Usuario", usuario ?? "");

                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    if (dr.Read())
                    {
                        resultado.Exito = Convert.ToInt32(dr["Resultado"]) > 0;
                        resultado.Mensaje = dr["Mensaje"].ToString();
                        resultado.Valor = dr["Prendas"] != DBNull.Value ? dr["Prendas"].ToString() : null;
                    }
                }
            }
            return resultado;
        }

        /// <summary>
        /// Grupos de NP aprobados (AGR_RecetasNP) de las recetas indicadas. Solo recetas con más de una NP.
        /// Si la tabla aún no existe, devuelve un diccionario vacío.
        /// </summary>
        public Dictionary<int, List<NPGrupoBE>> ObtenerGruposNPRecetas(IEnumerable<int> idsRecetas)
        {
            var resultado = new Dictionary<int, List<NPGrupoBE>>();
            string ids = string.Join(",", idsRecetas);
            if (string.IsNullOrEmpty(ids)) return resultado;

            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                string sql = @"
                    IF OBJECT_ID('dbo.AGR_RecetasNP', 'U') IS NOT NULL
                        SELECT G.IdRecetas, G.NP, G.EsPrincipal, G.Version, G.PrendasCombo
                        FROM dbo.AGR_RecetasNP G
                        WHERE G.Activo = 1
                          AND ',' + @Ids + ',' LIKE '%,' + CAST(G.IdRecetas AS VARCHAR(20)) + ',%'
                          AND G.IdRecetas IN (SELECT IdRecetas FROM dbo.AGR_RecetasNP WHERE Activo = 1 GROUP BY IdRecetas HAVING COUNT(*) > 1)
                        ORDER BY G.IdRecetas, G.EsPrincipal DESC, G.PrendasCombo DESC;";
                using (SqlCommand cmd = new SqlCommand(sql, cnx))
                {
                    cmd.Parameters.AddWithValue("@Ids", ids);
                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            int id = Convert.ToInt32(dr["IdRecetas"]);
                            List<NPGrupoBE> grupo;
                            if (!resultado.TryGetValue(id, out grupo))
                            {
                                grupo = new List<NPGrupoBE>();
                                resultado.Add(id, grupo);
                            }
                            grupo.Add(new NPGrupoBE
                            {
                                NP = dr["NP"].ToString(),
                                EsPrincipal = Convert.ToBoolean(dr["EsPrincipal"]),
                                Version = dr["Version"] != DBNull.Value ? dr["Version"].ToString() : "",
                                Prendas = Convert.ToInt32(dr["PrendasCombo"])
                            });
                        }
                    }
                }
            }
            return resultado;
        }

        public List<UsuarioBE> ListarUsuariosRoles()
        {
            List<UsuarioBE> lista = new List<UsuarioBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // Asumimos que crearás este SP en la base de datos
                    SqlCommand cmd = new SqlCommand("dbo.SP_ListarUsuariosRoles", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;

                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            UsuarioBE obj = new UsuarioBE();
                            obj.IDUsuario = Convert.ToInt32(dr["IdUsuario"]);
                            obj.NombreUsuario = dr["NombreUsuario"].ToString();
                            obj.IdRol = Convert.ToInt32(dr["IdRol"]);
                            obj.NombreRol = dr["NombreRol"].ToString();
                            lista.Add(obj);
                        }
                    }
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return lista;
        }

        public bool ActualizarRol(int idUsuario, int idRol)
        {
            bool exito = false;
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // Asumimos que crearás este SP en la base de datos
                    SqlCommand cmd = new SqlCommand("dbo.SP_ActualizarRolUsuario", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@IdUsuario", idUsuario);
                    cmd.Parameters.AddWithValue("@IdRol", idRol);

                    cnx.Open();
                    int filasAfectadas = cmd.ExecuteNonQuery();
                    exito = true;
                }
            }
            catch (Exception ex)
            {
                throw ex;
            }
            return exito;
        }

        #endregion

        // NUEVA FUNCIONALIDAD: BÚSQUEDA INVERSA
        public List<EstiloBE> ListarTodosLosEstilos()
        {
            List<EstiloBE> lstEstilos = new List<EstiloBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    SqlCommand cmd = new SqlCommand("SP_LISTAR_TODOS_ESTILOS", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            EstiloBE obj = new EstiloBE();
                            obj.CodEstiloCliente = dr.IsDBNull(dr.GetOrdinal("CodEstiloCliente")) ? "" : dr.GetString(dr.GetOrdinal("CodEstiloCliente"));
                            obj.CodEstiloPropio = dr.IsDBNull(dr.GetOrdinal("CodEstiloPropio")) ? "" : dr.GetString(dr.GetOrdinal("CodEstiloPropio"));
                            lstEstilos.Add(obj);
                        }
                    }
                }
            }
            catch (Exception ex) { throw ex; }
            return lstEstilos;
        }

        public VisitaBE ObtenerDatosEstiloInverso(string estiloBuscar, bool esPropio)
        {
            VisitaBE obj = new VisitaBE();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    SqlCommand cmd = new SqlCommand("SP_OBTENER_DATOS_ESTILO", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    cmd.Parameters.AddWithValue("@EstiloBuscar", estiloBuscar);
                    cmd.Parameters.AddWithValue("@EsPropio", esPropio);
                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        if (dr.Read())
                        {
                            obj.Cliente = dr.IsDBNull(dr.GetOrdinal("Cliente")) ? "" : dr.GetString(dr.GetOrdinal("Cliente"));
                            obj.Temporada = dr.IsDBNull(dr.GetOrdinal("Temporada")) ? "" : dr.GetString(dr.GetOrdinal("Temporada"));
                            obj.Estilo = dr.IsDBNull(dr.GetOrdinal("CodEstiloCliente")) ? "" : dr.GetString(dr.GetOrdinal("CodEstiloCliente"));
                            obj.EstiloPropio = dr.IsDBNull(dr.GetOrdinal("CodEstiloPropio")) ? "" : dr.GetString(dr.GetOrdinal("CodEstiloPropio"));
                        }
                    }
                }
            }
            catch (Exception ex) { throw ex; }
            return obj;
        }

        public List<EstiloBE> BuscarEstilosInversoAjax(string q, bool esPropio)
        {
            List<EstiloBE> lstEstilos = new List<EstiloBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    string filtro = "%" + q + "%";
                    string condicion = esPropio ? "Cod_EstPro LIKE @Q" : "COD_ESTCLI LIKE @Q";
                    string query = $@"
                        SELECT 
                            LTRIM(RTRIM(COD_ESTCLI)) AS 'CodEstiloCliente', 
                            LTRIM(RTRIM(Cod_EstPro)) AS 'CodEstiloPropio' 
                        FROM TG_ESTCLIEST 
                        WHERE COD_ESTCLI IS NOT NULL AND Cod_EstPro IS NOT NULL AND {condicion}";

                    SqlCommand cmd = new SqlCommand(query, cnx);
                    cmd.CommandType = CommandType.Text;
                    cmd.Parameters.AddWithValue("@Q", filtro);
                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            EstiloBE obj = new EstiloBE();
                            obj.CodEstiloCliente = dr.IsDBNull(dr.GetOrdinal("CodEstiloCliente")) ? "" : dr.GetString(dr.GetOrdinal("CodEstiloCliente"));
                            obj.CodEstiloPropio = dr.IsDBNull(dr.GetOrdinal("CodEstiloPropio")) ? "" : dr.GetString(dr.GetOrdinal("CodEstiloPropio"));
                            lstEstilos.Add(obj);
                        }
                    }
                }
            }
            catch (Exception ex) { throw ex; }
            return lstEstilos;
        }

        // 08/05/2026 - CMendez: Búsqueda por Item - ADO.NET puro, .NET Framework 4.8 compatible
        public ItemDatoCompletoBE BuscarDatosPorItem(string itemBusqueda)
        {
            ItemDatoCompletoBE resultadoCompleto = new ItemDatoCompletoBE();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    // Llamamos al SP existente: SP_ListarDatosPorItem
                    SqlCommand cmd = new SqlCommand("dbo.SP_ListarDatosPorItem", cnx);
                    cmd.CommandType = CommandType.StoredProcedure;
                    // El parámetro del SP es @Item (VARCHAR 200)
                    cmd.Parameters.AddWithValue("@Item", itemBusqueda ?? "");

                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        // 1. Primer Result Set: Cabecera
                        while (dr.Read())
                        {
                            resultadoCompleto.Cabecera.Add(new ItemDatoBE
                            {
                                // Columnas tal como las devuelve el SP
                                CodCliente         = dr["Cliente"]              != DBNull.Value ? dr["Cliente"].ToString().Trim()          : "",
                                CodTemcli          = dr["Temporada"]            != DBNull.Value ? dr["Temporada"].ToString().Trim()           : "",
                                CodItem            = dr["Item"]                 != DBNull.Value ? dr["Item"].ToString().Trim()             : "",
                                Ubicacion          = dr["Ubicacion"]            != DBNull.Value ? dr["Ubicacion"].ToString().Trim()            : "",
                                CodTecnica         = dr["Cod_Tecnica"]          != DBNull.Value ? dr["Cod_Tecnica"].ToString().Trim()          : "",
                                DescripcionTecnica = dr["Tecnica"]              != DBNull.Value ? dr["Tecnica"].ToString().Trim()  : ""
                            });
                        }

                        // 2. Segundo Result Set: Estilos
                        if (dr.NextResult())
                        {
                            while (dr.Read())
                            {
                                resultadoCompleto.Estilos.Add(new EstiloBE
                                {
                                    CodEstiloCliente = dr["CodEstiloCliente"] != DBNull.Value ? dr["CodEstiloCliente"].ToString().Trim() : "",
                                    CodEstiloPropio = dr["CodEstiloPropio"] != DBNull.Value ? dr["CodEstiloPropio"].ToString().Trim() : ""
                                });
                            }
                        }

                        // 3. Tercer Result Set: Combos
                        if (dr.NextResult())
                        {
                            while (dr.Read())
                            {
                                string combo = dr["Combo"] != DBNull.Value ? dr["Combo"].ToString().Trim() : "";
                                if (!string.IsNullOrEmpty(combo))
                                {
                                    resultadoCompleto.Combos.Add(combo);
                                }
                            }
                        }
                    }

                    // Búsqueda de respaldo (Fallback) para Combo
                    // Si el SP no trajo ningún combo, se busca en LG_ITEMCOMB,
                    // salvo que el cliente del item esté en AGR_ClientesEspecialesCombo:
                    // en ese caso el combo queda vacío y el usuario lo escribe a mano.
                    if (resultadoCompleto.Combos.Count == 0 && !string.IsNullOrEmpty(itemBusqueda))
                    {
                        resultadoCompleto.ClienteEspecial = EsClienteEspecialCombo(cnx, itemBusqueda);
                    }

                    if (resultadoCompleto.Combos.Count == 0 && !resultadoCompleto.ClienteEspecial && !string.IsNullOrEmpty(itemBusqueda))
                    {
                        string queryCombo = "SELECT LTRIM(RTRIM(REPLACE(REPLACE(a.Des_Comb, '-', ''), '''', ''))) AS Des_Comb FROM LG_ITEMCOMB a WHERE a.Cod_Item = @ItemBusq";
                        using (SqlCommand cmdCombo = new SqlCommand(queryCombo, cnx))
                        {
                            cmdCombo.Parameters.AddWithValue("@ItemBusq", itemBusqueda);
                            using (SqlDataReader drCombo = cmdCombo.ExecuteReader())
                            {
                                while (drCombo.Read())
                                {
                                    string comboFallback = drCombo["Des_Comb"] != DBNull.Value ? drCombo["Des_Comb"].ToString().Trim() : "";
                                    if (!string.IsNullOrEmpty(comboFallback))
                                    {
                                        resultadoCompleto.Combos.Add(comboFallback);
                                    }
                                }
                            }
                        }
                    }
                }
            }
            catch (Exception ex) { throw ex; }
            return resultadoCompleto;
        }

        /// <summary>
        /// ¿El cliente del item está en AGR_ClientesEspecialesCombo (Activo = 1)?
        /// Tolera que la tabla aún no exista (despliegue sin el script): devuelve false y todo queda como antes.
        /// </summary>
        private static bool EsClienteEspecialCombo(SqlConnection cnx, string item)
        {
            const string sql = @"
                IF OBJECT_ID('dbo.AGR_ClientesEspecialesCombo', 'U') IS NOT NULL
                    SELECT COUNT(*)
                    FROM dbo.AGR_ClientesEspecialesCombo E
                    WHERE E.Activo = 1
                      AND E.CodCliente IN (SELECT LTRIM(RTRIM(A.Cod_Cliente)) FROM LG_ITEMTEMCLI A WHERE A.Cod_Item = @Item)
                ELSE
                    SELECT 0";
            try
            {
                using (SqlCommand cmd = new SqlCommand(sql, cnx))
                {
                    cmd.Parameters.Add("@Item", SqlDbType.VarChar, 20).Value = item.Trim();
                    return Convert.ToInt32(cmd.ExecuteScalar()) > 0;
                }
            }
            catch (SqlException)
            {
                // Si no se puede consultar la lista, se conserva el comportamiento anterior (con respaldo)
                return false;
            }
        }

        public List<VisitaBE> ListarRecetasEliminadas(string fechaInicio, string fechaFin)
        {
            List<VisitaBE> lista = new List<VisitaBE>();
            try
            {
                using (SqlConnection cnx = new SqlConnection(ConnectionString))
                {
                    string sql = @"
                        SELECT 
                            IdRecetaEliminada, NP, OperarioUDP, Tecnica,
                            CONVERT(VARCHAR, FechaUDP, 103) AS FechaUDP,
                            Concepto, Ubicacion, Combo, Cliente, Estilo, Prendas,
                            Temporada, Item, EstiloPropio, MotivoEliminacion, UsuarioEliminacion,
                            CONVERT(VARCHAR, FechaEliminacion, 103) + ' ' + CONVERT(VARCHAR, FechaEliminacion, 108) AS FechaEliminacion
                        FROM AGR_RecetasEliminadas
                        WHERE CAST(FechaEliminacion AS DATE) BETWEEN @FechaInicio AND @FechaFin
                        ORDER BY FechaEliminacion DESC";

                    SqlCommand cmd = new SqlCommand(sql, cnx);
                    
                    DateTime fInicio = DateTime.ParseExact(fechaInicio, "dd/MM/yyyy", CultureInfo.InvariantCulture);
                    DateTime fFin = DateTime.ParseExact(fechaFin, "dd/MM/yyyy", CultureInfo.InvariantCulture);

                    cmd.Parameters.AddWithValue("@FechaInicio", fInicio);
                    cmd.Parameters.AddWithValue("@FechaFin", fFin);

                    cnx.Open();
                    using (SqlDataReader dr = cmd.ExecuteReader())
                    {
                        while (dr.Read())
                        {
                            lista.Add(new VisitaBE
                            {
                                hdnIdVisita = Convert.ToInt32(dr["IdRecetaEliminada"]),
                                Dato = dr["IdRecetaEliminada"].ToString(),
                                NP = dr["NP"].ToString(),
                                Operario = dr["OperarioUDP"].ToString(),
                                Tecnica = dr["Tecnica"].ToString(),
                                FechaUDP = dr["FechaUDP"].ToString(),
                                Observaciones = dr["Concepto"].ToString(),
                                Ubicacion = dr["Ubicacion"].ToString(),
                                ComboCabecera = dr["Combo"].ToString(),
                                Cliente = dr["Cliente"].ToString(),
                                Estilo = dr["Estilo"].ToString(),
                                PrendasReq = dr["Prendas"].ToString(),
                                Temporada = dr["Temporada"].ToString(),
                                Item = dr["Item"].ToString(),
                                EstiloPropio = dr["EstiloPropio"].ToString(),
                                MotivoEliminacion = dr["MotivoEliminacion"].ToString(),
                                UsuarioEliminacion = dr["UsuarioEliminacion"].ToString(),
                                FechaEliminacion = dr["FechaEliminacion"].ToString()
                            });
                        }
                    }
                }
            }
            catch (Exception ex) { throw ex; }
            return lista;
        }

    }
}
