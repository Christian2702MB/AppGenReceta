using AppGenReceta.BE;
using AppGenReceta.DA;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

namespace AppGenReceta.BL
{
    /// <summary>
    /// Reglas del módulo Logística: Horizonte de Stock, Consumo Real, Receta vs Fórmula y parámetros.
    /// </summary>
    public class Logistica_BL
    {
        private const string BaseERP = "ERP";
        private const string BaseApp = "APP";

        // =====================================================================================
        // HORIZONTE DE STOCK
        // =====================================================================================

        /// <summary>
        /// Proyecta la demanda de las NP pendientes del ERP por semana y la compara con el stock.
        /// baseStock: "ERP" (almacenes del ERP) o "APP" (stock del aplicativo) para cobertura y sugerido.
        /// cliente: filtra la demanda por cliente (vacío = todos).
        /// </summary>
        public LOG_HorizonteBE CalcularHorizonte(int semanas, string baseStock, string cliente)
        {
            if (semanas < 1) semanas = 1;
            if (semanas > 26) semanas = 26;
            baseStock = string.Equals(baseStock, BaseApp, StringComparison.OrdinalIgnoreCase) ? BaseApp : BaseERP;

            DateTime desde = DateTime.Today;
            DateTime hasta = desde.AddDays(semanas * 7);
            var da = new Logistica_DA();

            var noEstimables = new List<LOG_NPNoEstimableBE>();
            var demanda = da.ObtenerDemandaProyectada(desde, hasta, noEstimables);
            var r = new LOG_HorizonteBE
            {
                FechaCalculo = DateTime.Now.ToString("dd/MM/yyyy HH:mm"),
                BaseStock = baseStock,
                Semanas = semanas
            };
            r.Clientes = demanda.Select(d => d.Cliente).Concat(noEstimables.Select(n => n.Cliente))
                                .Where(c => !string.IsNullOrEmpty(c)).Distinct().OrderBy(c => c).ToList();

            if (!string.IsNullOrEmpty(cliente))
            {
                demanda = demanda.Where(d => d.Cliente == cliente).ToList();
                noEstimables = noEstimables.Where(n => n.Cliente == cliente).ToList();
            }

            for (int w = 0; w < semanas; w++)
                r.EtiquetasSemanas.Add("S" + (w + 1) + " " + desde.AddDays(w * 7).ToString("dd/MM"));

            // Parámetros
            var generales = da.ListarParametrosGenerales().ToDictionary(p => p.Clave, p => p.Valor);
            int ltDef = LeerEntero(generales, "LeadTimeDias", 30);
            int ssDef = LeerEntero(generales, "StockSeguridadDias", 7);
            r.AnticipacionDias = LeerEntero(generales, "AnticipacionEstampadoDias", 21);
            var porInsumo = da.ListarParametrosInsumo().ToDictionary(p => p.CodInsumo, p => p, StringComparer.OrdinalIgnoreCase);

            // Stocks
            var erp = da.ObtenerStockInsumosERP().ToDictionary(s => s.CodInsumo, s => s, StringComparer.OrdinalIgnoreCase);
            var app = new Dictionary<string, LIQ_StockInsumoBE>(StringComparer.OrdinalIgnoreCase);
            foreach (var s in new LiquidacionStockReq_BL().ListarStockActual().Where(x => x.OrdenFila == 1 && !string.IsNullOrEmpty(x.CodInsumo)))
            {
                s.CodInsumo = s.CodInsumo.Trim();
                if (!app.ContainsKey(s.CodInsumo)) app[s.CodInsumo] = s;
            }

            var demandaPorInsumo = demanda.GroupBy(d => d.CodInsumo, StringComparer.OrdinalIgnoreCase)
                                          .ToDictionary(g => g.Key, g => g.ToList(), StringComparer.OrdinalIgnoreCase);

            // Universo: insumos con demanda o con stock (ERP o aplicativo)
            var codigos = new HashSet<string>(demandaPorInsumo.Keys, StringComparer.OrdinalIgnoreCase);
            foreach (var s in erp.Values) if (s.StockERP > 0) codigos.Add(s.CodInsumo);
            foreach (var s in app.Values) if (s.StockActual > 0) codigos.Add(s.CodInsumo);

            foreach (string cod in codigos)
            {
                LOG_ParametroInsumoBE p;
                porInsumo.TryGetValue(cod, out p);
                if (p != null && !p.Activo) continue;   // insumo excluido por Logística

                LOG_StockERPBE se; erp.TryGetValue(cod, out se);
                LIQ_StockInsumoBE sa; app.TryGetValue(cod, out sa);
                List<LOG_DemandaNPBE> filas;
                if (!demandaPorInsumo.TryGetValue(cod, out filas)) filas = new List<LOG_DemandaNPBE>();

                var fila = new LOG_HorizonteInsumoBE
                {
                    CodInsumo = cod,
                    Descripcion = se != null && se.Descripcion != "" ? se.Descripcion : (sa != null ? sa.Descripcion : cod),
                    Unidad = se != null && se.Unidad != "" ? se.Unidad : (sa != null ? sa.UnidadMedida : ""),
                    Familia = se != null ? se.Familia : "",
                    StockERP = se != null ? se.StockERP : 0,
                    StockApp = sa != null ? sa.StockActual : 0,
                    PrecioUltCompra = se != null ? se.PrecioUltCompra : 0,
                    Moneda = se != null ? se.Moneda : "",
                    LeadTimeDias = p != null && p.LeadTimeDias.HasValue ? p.LeadTimeDias.Value : ltDef,
                    StockSeguridadDias = p != null && p.StockSeguridadDias.HasValue ? p.StockSeguridadDias.Value : ssDef,
                    LoteMinimoKg = p != null && p.LoteMinimoKg.HasValue ? p.LoteMinimoKg.Value : 0,
                    NPs = filas.Select(f => f.NP).Distinct().Count()
                };
                fila.UnidadNoKg = !string.IsNullOrEmpty(fila.Unidad) && !string.Equals(fila.Unidad, "KG", StringComparison.OrdinalIgnoreCase);
                fila.StockBase = baseStock == BaseApp ? fila.StockApp : fila.StockERP;

                // Demanda por semana (las NP con fecha de estampado vencida caen en la semana 1)
                var sem = new decimal[semanas];
                foreach (var f in filas)
                {
                    int idx = (int)Math.Floor((f.FechaEstampado.Date - desde).TotalDays / 7.0);
                    if (idx < 0) idx = 0;
                    if (idx >= semanas) continue;
                    sem[idx] += f.Gramos / 1000m;
                }
                fila.DemandaSemanas = sem.Select(x => Math.Round(x, 3)).ToList();
                fila.DemandaTotalKg = Math.Round(sem.Sum(), 3);
                fila.DemandaDiariaKg = fila.DemandaTotalKg / (semanas * 7m);
                decimal gramosTot = filas.Sum(f => f.Gramos);
                fila.PctConfianzaAlta = gramosTot > 0 ? Math.Round(100m * filas.Where(f => f.Confianza == "Alta").Sum(f => f.Gramos) / gramosTot, 1) : 0;

                CalcularRecomendacion(fila, sem, desde);
                r.Insumos.Add(fila);
            }

            r.Insumos = r.Insumos.OrderBy(i => i.OrdenEstado).ThenByDescending(i => i.MontoSugerido).ThenByDescending(i => i.DemandaTotalKg).ToList();
            r.Detalle = demanda.Where(d => d.Gramos > 0).OrderBy(d => d.FechaEstampado).ThenBy(d => d.NP).ToList();
            r.NoEstimables = noEstimables;
            r.NPsProyectadas = demanda.Select(d => d.NP).Distinct().Count();
            r.PrendasProyectadas = demanda.GroupBy(d => d.NP).Sum(g => g.First().Prendas);
            r.NPsNoEstimables = noEstimables.Count;
            r.PrendasNoEstimables = noEstimables.Sum(n => n.Prendas);
            r.ComprarYa = r.Insumos.Count(i => i.Estado == "Comprar ya");
            r.Pronto = r.Insumos.Count(i => i.Estado == "Pronto");
            r.MontoSugeridoUSD = r.Insumos.Where(i => i.Moneda == "USD").Sum(i => i.MontoSugerido);
            return r;
        }

        /// <summary>
        /// Cobertura, fecha de quiebre, punto de pedido, sugerido de compra y semáforo de un insumo.
        /// </summary>
        private static void CalcularRecomendacion(LOG_HorizonteInsumoBE f, decimal[] sem, DateTime desde)
        {
            decimal stock = f.StockBase > 0 ? f.StockBase : 0;

            if (f.DemandaTotalKg <= 0)
            {
                f.Estado = "Sin demanda";
                f.OrdenEstado = 4;
                f.FechaQuiebre = "";
                return;
            }

            // Fecha de quiebre: primera semana en que la demanda acumulada supera el stock (interpolada)
            decimal acumulado = 0;
            decimal? diasQuiebre = null;
            for (int w = 0; w < sem.Length; w++)
            {
                if (sem[w] > 0 && acumulado + sem[w] > stock)
                {
                    diasQuiebre = w * 7m + 7m * (stock - acumulado) / sem[w];
                    break;
                }
                acumulado += sem[w];
            }

            f.CoberturaDias = diasQuiebre.HasValue
                ? Math.Round(diasQuiebre.Value, 1)
                : (f.DemandaDiariaKg > 0 ? Math.Round(stock / f.DemandaDiariaKg, 1) : (decimal?)null);
            f.FechaQuiebre = diasQuiebre.HasValue ? desde.AddDays((double)diasQuiebre.Value).ToString("dd/MM/yyyy") : "Fuera del horizonte";

            f.PuntoPedidoKg = Math.Round(f.DemandaDiariaKg * (f.LeadTimeDias + f.StockSeguridadDias), 3);

            decimal sugerido = f.DemandaTotalKg + f.DemandaDiariaKg * f.StockSeguridadDias - stock;
            if (sugerido < 0) sugerido = 0;
            if (sugerido > 0 && f.LoteMinimoKg > 0)
                sugerido = Math.Ceiling(sugerido / f.LoteMinimoKg) * f.LoteMinimoKg;
            f.SugeridoKg = Math.Round(sugerido, 3);
            f.MontoSugerido = Math.Round(f.SugeridoKg * f.PrecioUltCompra, 2);

            decimal cobertura = f.CoberturaDias ?? decimal.MaxValue;
            if (stock <= 0 || cobertura < f.LeadTimeDias)
            {
                f.Estado = "Comprar ya";
                f.OrdenEstado = 1;
            }
            else if (cobertura < f.LeadTimeDias + f.StockSeguridadDias + 14)
            {
                f.Estado = "Pronto";
                f.OrdenEstado = 2;
            }
            else
            {
                f.Estado = "OK";
                f.OrdenEstado = 3;
            }
        }

        private static int LeerEntero(Dictionary<string, string> d, string clave, int porDefecto)
        {
            string v;
            int n;
            return d.TryGetValue(clave, out v) && int.TryParse(v, out n) ? n : porDefecto;
        }

        // =====================================================================================
        // CONSUMO REAL
        // =====================================================================================

        public LOG_ConsumoRealBE ObtenerConsumoReal(DateTime desde, DateTime hasta)
        {
            var r = new Logistica_DA().ObtenerConsumoReal(desde, hasta.AddDays(1));
            foreach (var m in r.PorMes)
                m.Monto = Math.Round((m.KgProduccion + m.KgDesarrollo) * m.PrecioUltCompra, 2);
            return r;
        }

        // =====================================================================================
        // RECETA VS FORMULA
        // =====================================================================================

        public LOG_RecetaFormulaBE ObtenerRecetaVsFormula(DateTime desde, DateTime hasta)
        {
            var r = new Logistica_DA().ObtenerRecetaVsFormula(desde, hasta.AddDays(1));
            foreach (var d in r.Detalle)
            {
                d.PctFormula = Math.Round(d.PctFormula, 2);
                d.PctReceta = Math.Round(d.PctReceta, 2);
                d.Desviacion = Math.Round(d.PctFormula - d.PctReceta, 2);
                if (!d.EnReceta) d.Estado = "Agregado en fórmula";
                else if (!d.EnFormula) d.Estado = "No usado en fórmula";
                else if (Math.Abs(d.Desviacion) <= 2m) d.Estado = "Similar";
                else d.Estado = "Ajustado";
            }

            r.Ranking = r.Detalle
                .GroupBy(d => d.CodInsumo)
                .Select(g => new LOG_RecetaFormulaInsumoBE
                {
                    CodInsumo = g.Key,
                    Descripcion = g.First().Descripcion,
                    Pares = g.Count(),
                    DesviacionPromedio = Math.Round(g.Average(x => Math.Abs(x.Desviacion)), 2),
                    AgregadoEnFormula = g.Count(x => !x.EnReceta),
                    NoUsadoEnFormula = g.Count(x => !x.EnFormula)
                })
                .OrderByDescending(x => x.DesviacionPromedio)
                .ToList();
            return r;
        }

        // =====================================================================================
        // PARAMETROS
        // =====================================================================================

        public List<LOG_ParametroGeneralBE> ListarParametrosGenerales()
        {
            return new Logistica_DA().ListarParametrosGenerales();
        }

        public List<LOG_ParametroInsumoBE> ListarParametrosInsumo()
        {
            return new Logistica_DA().ListarParametrosInsumo();
        }

        public LIQ_TransicionResultadoBE GuardarParametroInsumo(LOG_ParametroInsumoBE p, string usuario)
        {
            if (p == null || string.IsNullOrWhiteSpace(p.CodInsumo))
                return new LIQ_TransicionResultadoBE { Exito = false, Mensaje = "Insumo no válido." };
            return new Logistica_DA().GuardarParametroInsumo(p, usuario);
        }

        public LIQ_TransicionResultadoBE GuardarParametroGeneral(string clave, string valor, string usuario)
        {
            valor = (valor ?? "").Trim();
            if (clave == "AlmacenesERP")
            {
                if (valor == "" || valor.Split(',').Any(a => a.Trim() == "" || a.Trim().Length > 3))
                    return new LIQ_TransicionResultadoBE { Exito = false, Mensaje = "Indique los códigos de almacén separados por coma (ej.: 60,90)." };
            }
            else
            {
                decimal n;
                if (!decimal.TryParse(valor, NumberStyles.Number, CultureInfo.InvariantCulture, out n) || n < 0 || n > 365)
                    return new LIQ_TransicionResultadoBE { Exito = false, Mensaje = "El valor debe ser un número entre 0 y 365." };
                if (clave != "GramosPrendaDefecto" && n != Math.Floor(n))
                    return new LIQ_TransicionResultadoBE { Exito = false, Mensaje = "Los días deben ser un número entero." };
            }
            return new Logistica_DA().GuardarParametroGeneral(clave, valor, usuario);
        }
    }
}
