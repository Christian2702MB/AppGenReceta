using AppGenReceta.BE;
using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Data.SqlClient;

namespace AppGenReceta.DA
{
    /// <summary>
    /// Acceso a datos del módulo Logística (script Scripts_SQL/Modulo_Logistica.sql).
    /// </summary>
    public class Logistica_DA
    {
        private string ConnectionString = ConfigurationManager.ConnectionStrings["AppGenReceta_SQL"].ConnectionString;

        private static decimal Dec(object v) { return v == DBNull.Value ? 0m : Convert.ToDecimal(v); }
        private static int Ent(object v) { return v == DBNull.Value ? 0 : Convert.ToInt32(v); }
        private static string Txt(object v) { return v == DBNull.Value ? "" : v.ToString(); }

        public List<LOG_DemandaNPBE> ObtenerDemandaProyectada(DateTime desde, DateTime hasta, List<LOG_NPNoEstimableBE> noEstimables)
        {
            var lista = new List<LOG_DemandaNPBE>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.LOG_SP_DemandaProyectada", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.CommandTimeout = 300;
                cmd.Parameters.AddWithValue("@Desde", desde);
                cmd.Parameters.AddWithValue("@Hasta", hasta);
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(new LOG_DemandaNPBE
                        {
                            NP = Txt(dr["NP"]),
                            CodCliente = Txt(dr["CodCliente"]),
                            Cliente = Txt(dr["Cliente"]),
                            EstiloPropio = Txt(dr["EstPro"]),
                            EstiloCliente = Txt(dr["EstCli"]),
                            Prendas = Ent(dr["Prendas"]),
                            FechaDespacho = Convert.ToDateTime(dr["FechaDespacho"]),
                            FechaEstampado = Convert.ToDateTime(dr["FechaEstampado"]),
                            CodInsumo = Txt(dr["CodInsumo"]).Trim(),
                            Gramos = Dec(dr["Gramos"]),
                            GramosPorPrenda = Dec(dr["GramosPorPrenda"]),
                            ConsumidoG = Dec(dr["ConsumidoG"]),
                            Confianza = Txt(dr["Confianza"])
                        });
                    }

                    if (dr.NextResult() && noEstimables != null)
                    {
                        while (dr.Read())
                        {
                            noEstimables.Add(new LOG_NPNoEstimableBE
                            {
                                NP = Txt(dr["NP"]),
                                Cliente = Txt(dr["Cliente"]),
                                EstiloPropio = Txt(dr["EstPro"]),
                                EstiloCliente = Txt(dr["EstCli"]),
                                Prendas = Ent(dr["Prendas"]),
                                FechaDespacho = Convert.ToDateTime(dr["FechaDespacho"]),
                                FechaEstampado = Convert.ToDateTime(dr["FechaEstampado"])
                            });
                        }
                    }
                }
            }
            return lista;
        }

        public List<LOG_StockERPBE> ObtenerStockInsumosERP()
        {
            var lista = new List<LOG_StockERPBE>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.LOG_SP_StockInsumosERP", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.CommandTimeout = 300;
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(new LOG_StockERPBE
                        {
                            CodInsumo = Txt(dr["CodInsumo"]).Trim(),
                            Descripcion = Txt(dr["Descripcion"]),
                            Unidad = Txt(dr["Unidad"]),
                            Familia = Txt(dr["Familia"]),
                            StockERP = Dec(dr["StockERP"]),
                            PrecioUltCompra = Dec(dr["PrecioUltCompra"]),
                            Moneda = Txt(dr["Moneda"])
                        });
                    }
                }
            }
            return lista;
        }

        public List<LOG_ParametroGeneralBE> ListarParametrosGenerales()
        {
            var lista = new List<LOG_ParametroGeneralBE>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.LOG_SP_ParametrosGenerales_Listar", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(new LOG_ParametroGeneralBE
                        {
                            Clave = Txt(dr["Clave"]),
                            Valor = Txt(dr["Valor"]),
                            Descripcion = Txt(dr["Descripcion"]),
                            Usuario = Txt(dr["Usuario"]),
                            FechaActualizacion = dr["FechaActualizacion"] == DBNull.Value ? "" : Convert.ToDateTime(dr["FechaActualizacion"]).ToString("dd/MM/yyyy HH:mm")
                        });
                    }
                }
            }
            return lista;
        }

        public LIQ_TransicionResultadoBE GuardarParametroGeneral(string clave, string valor, string usuario)
        {
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.LOG_SP_ParametroGeneral_Guardar", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@Clave", clave ?? "");
                cmd.Parameters.AddWithValue("@Valor", valor ?? "");
                cmd.Parameters.AddWithValue("@Usuario", usuario ?? "");
                cnx.Open();
                return LeerResultado(cmd);
            }
        }

        public List<LOG_ParametroInsumoBE> ListarParametrosInsumo()
        {
            var lista = new List<LOG_ParametroInsumoBE>();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.LOG_SP_ParametrosInsumo_Listar", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        lista.Add(new LOG_ParametroInsumoBE
                        {
                            CodInsumo = Txt(dr["CodInsumo"]).Trim(),
                            Descripcion = Txt(dr["Descripcion"]),
                            Unidad = Txt(dr["Unidad"]),
                            Familia = Txt(dr["Familia"]),
                            LeadTimeDias = dr["LeadTimeDias"] == DBNull.Value ? (int?)null : Convert.ToInt32(dr["LeadTimeDias"]),
                            StockSeguridadDias = dr["StockSeguridadDias"] == DBNull.Value ? (int?)null : Convert.ToInt32(dr["StockSeguridadDias"]),
                            LoteMinimoKg = dr["LoteMinimoKg"] == DBNull.Value ? (decimal?)null : Convert.ToDecimal(dr["LoteMinimoKg"]),
                            Activo = dr["Activo"] == DBNull.Value || Convert.ToBoolean(dr["Activo"]),
                            Usuario = Txt(dr["Usuario"]),
                            FechaActualizacion = dr["FechaActualizacion"] == DBNull.Value ? "" : Convert.ToDateTime(dr["FechaActualizacion"]).ToString("dd/MM/yyyy HH:mm")
                        });
                    }
                }
            }
            return lista;
        }

        public LIQ_TransicionResultadoBE GuardarParametroInsumo(LOG_ParametroInsumoBE p, string usuario)
        {
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.LOG_SP_ParametroInsumo_Guardar", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.AddWithValue("@CodInsumo", p.CodInsumo ?? "");
                cmd.Parameters.AddWithValue("@LeadTimeDias", p.LeadTimeDias.HasValue ? (object)p.LeadTimeDias.Value : DBNull.Value);
                cmd.Parameters.AddWithValue("@StockSeguridadDias", p.StockSeguridadDias.HasValue ? (object)p.StockSeguridadDias.Value : DBNull.Value);
                cmd.Parameters.AddWithValue("@LoteMinimoKg", p.LoteMinimoKg.HasValue ? (object)p.LoteMinimoKg.Value : DBNull.Value);
                cmd.Parameters.AddWithValue("@Activo", p.Activo);
                cmd.Parameters.AddWithValue("@Usuario", usuario ?? "");
                cnx.Open();
                return LeerResultado(cmd);
            }
        }

        public LOG_ConsumoRealBE ObtenerConsumoReal(DateTime desde, DateTime hasta)
        {
            var r = new LOG_ConsumoRealBE();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.LOG_SP_ConsumoReal", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.CommandTimeout = 300;
                cmd.Parameters.AddWithValue("@Desde", desde);
                cmd.Parameters.AddWithValue("@Hasta", hasta);
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    while (dr.Read())
                    {
                        r.PorMes.Add(new LOG_ConsumoMesBE
                        {
                            Mes = Txt(dr["Mes"]),
                            CodInsumo = Txt(dr["CodInsumo"]).Trim(),
                            Descripcion = Txt(dr["Descripcion"]),
                            KgProduccion = Dec(dr["KgProduccion"]),
                            KgDesarrollo = Dec(dr["KgDesarrollo"]),
                            PrecioUltCompra = Dec(dr["PrecioUltCompra"]),
                            Moneda = Txt(dr["Moneda"])
                        });
                    }
                    if (dr.NextResult())
                        while (dr.Read()) r.PorTecnica.Add(LeerGramosPrenda(dr, "Tecnica"));
                    if (dr.NextResult())
                        while (dr.Read()) r.PorCliente.Add(LeerGramosPrenda(dr, "Cliente"));
                }
            }
            return r;
        }

        public LOG_RecetaFormulaBE ObtenerRecetaVsFormula(DateTime desde, DateTime hasta)
        {
            var r = new LOG_RecetaFormulaBE();
            using (SqlConnection cnx = new SqlConnection(ConnectionString))
            {
                SqlCommand cmd = new SqlCommand("dbo.LOG_SP_RecetaVsFormula", cnx);
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.CommandTimeout = 300;
                cmd.Parameters.AddWithValue("@Desde", desde);
                cmd.Parameters.AddWithValue("@Hasta", hasta);
                cnx.Open();
                using (SqlDataReader dr = cmd.ExecuteReader())
                {
                    if (dr.Read())
                    {
                        r.TotalFormulas = Ent(dr["TotalFormulas"]);
                        r.FormulasConReceta = Ent(dr["FormulasConReceta"]);
                        r.TotalRecetas = Ent(dr["TotalRecetas"]);
                        r.RecetasConFormula = Ent(dr["RecetasConFormula"]);
                    }
                    if (dr.NextResult())
                    {
                        while (dr.Read())
                        {
                            r.Detalle.Add(new LOG_RecetaFormulaDetBE
                            {
                                IdFormula = Ent(dr["IdFormula"]),
                                NP = Txt(dr["NP"]),
                                Cliente = Txt(dr["Cliente"]),
                                EstiloPropio = Txt(dr["EstiloPropio"]),
                                Item = Txt(dr["Item"]),
                                Combo = Txt(dr["Combo"]),
                                Tecnica = Txt(dr["Tecnica"]),
                                FechaCreacion = dr["FechaCreacion"] == DBNull.Value ? "" : Convert.ToDateTime(dr["FechaCreacion"]).ToString("dd/MM/yyyy"),
                                IdRecetas = Ent(dr["IdRecetas"]),
                                Criterio = Txt(dr["Criterio"]),
                                CodInsumo = Txt(dr["CodInsumo"]).Trim(),
                                Descripcion = Txt(dr["Descripcion"]),
                                PctFormula = Dec(dr["PctFormula"]),
                                PctReceta = Dec(dr["PctReceta"]),
                                EnFormula = Convert.ToBoolean(dr["EnFormula"]),
                                EnReceta = Convert.ToBoolean(dr["EnReceta"])
                            });
                        }
                    }
                }
            }
            return r;
        }

        private static LOG_GramosPrendaBE LeerGramosPrenda(SqlDataReader dr, string columnaGrupo)
        {
            return new LOG_GramosPrendaBE
            {
                Grupo = Txt(dr[columnaGrupo]),
                Formulas = Ent(dr["Formulas"]),
                Prendas = Dec(dr["Prendas"]),
                Kg = Dec(dr["Kg"]),
                GramosPorPrenda = Dec(dr["GramosPorPrenda"])
            };
        }

        private static LIQ_TransicionResultadoBE LeerResultado(SqlCommand cmd)
        {
            var resultado = new LIQ_TransicionResultadoBE { Exito = false, Mensaje = "No se pudo guardar." };
            using (SqlDataReader dr = cmd.ExecuteReader())
            {
                if (dr.Read())
                {
                    resultado.Exito = Convert.ToInt32(dr["Resultado"]) > 0;
                    resultado.Mensaje = dr["Mensaje"].ToString();
                }
            }
            return resultado;
        }
    }
}
