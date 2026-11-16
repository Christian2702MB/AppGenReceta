using System;
using System.Collections.Generic;

namespace AppGenReceta.BE
{
    /// <summary>
    /// Demanda proyectada de una NP pendiente del ERP para un insumo (LOG_SP_DemandaProyectada).
    /// </summary>
    [Serializable]
    public class LOG_DemandaNPBE
    {
        public string NP { get; set; }
        public string CodCliente { get; set; }
        public string Cliente { get; set; }
        public string EstiloPropio { get; set; }
        public string EstiloCliente { get; set; }
        public int Prendas { get; set; }
        public DateTime FechaDespacho { get; set; }
        public DateTime FechaEstampado { get; set; }
        public string CodInsumo { get; set; }
        public decimal Gramos { get; set; }
        public decimal GramosPorPrenda { get; set; }
        public decimal ConsumidoG { get; set; }
        public string Confianza { get; set; }   // Alta = historial del estilo; Media = receta + tecnica
    }

    /// <summary>
    /// NP pendiente sin receta ni formula: su demanda no se puede estimar.
    /// </summary>
    [Serializable]
    public class LOG_NPNoEstimableBE
    {
        public string NP { get; set; }
        public string Cliente { get; set; }
        public string EstiloPropio { get; set; }
        public string EstiloCliente { get; set; }
        public int Prendas { get; set; }
        public DateTime FechaDespacho { get; set; }
        public DateTime FechaEstampado { get; set; }
    }

    [Serializable]
    public class LOG_StockERPBE
    {
        public string CodInsumo { get; set; }
        public string Descripcion { get; set; }
        public string Unidad { get; set; }
        public string Familia { get; set; }
        public decimal StockERP { get; set; }
        public decimal PrecioUltCompra { get; set; }
        public string Moneda { get; set; }
    }

    [Serializable]
    public class LOG_ParametroGeneralBE
    {
        public string Clave { get; set; }
        public string Valor { get; set; }
        public string Descripcion { get; set; }
        public string Usuario { get; set; }
        public string FechaActualizacion { get; set; }
    }

    [Serializable]
    public class LOG_ParametroInsumoBE
    {
        public string CodInsumo { get; set; }
        public string Descripcion { get; set; }
        public string Unidad { get; set; }
        public string Familia { get; set; }
        public int? LeadTimeDias { get; set; }          // null = valor general
        public int? StockSeguridadDias { get; set; }    // null = valor general
        public decimal? LoteMinimoKg { get; set; }
        public bool Activo { get; set; }
        public string Usuario { get; set; }
        public string FechaActualizacion { get; set; }
    }

    /// <summary>
    /// Fila del Horizonte de Stock: un insumo con su demanda por semana y la recomendación de compra.
    /// </summary>
    [Serializable]
    public class LOG_HorizonteInsumoBE
    {
        public string CodInsumo { get; set; }
        public string Descripcion { get; set; }
        public string Unidad { get; set; }
        public string Familia { get; set; }
        public decimal StockERP { get; set; }
        public decimal StockApp { get; set; }
        public decimal StockBase { get; set; }          // stock usado para el cálculo (ERP o aplicativo)
        public List<decimal> DemandaSemanas { get; set; }
        public decimal DemandaTotalKg { get; set; }
        public decimal DemandaDiariaKg { get; set; }
        public decimal? CoberturaDias { get; set; }     // null = sin demanda
        public string FechaQuiebre { get; set; }
        public int LeadTimeDias { get; set; }
        public int StockSeguridadDias { get; set; }
        public decimal LoteMinimoKg { get; set; }
        public decimal PuntoPedidoKg { get; set; }
        public decimal SugeridoKg { get; set; }
        public decimal PrecioUltCompra { get; set; }
        public string Moneda { get; set; }
        public decimal MontoSugerido { get; set; }
        public string Estado { get; set; }              // Comprar ya / Pronto / OK / Sin demanda
        public int OrdenEstado { get; set; }
        public decimal PctConfianzaAlta { get; set; }
        public int NPs { get; set; }
        public bool UnidadNoKg { get; set; }

        public LOG_HorizonteInsumoBE()
        {
            DemandaSemanas = new List<decimal>();
        }
    }

    [Serializable]
    public class LOG_HorizonteBE
    {
        public string FechaCalculo { get; set; }
        public string BaseStock { get; set; }
        public int Semanas { get; set; }
        public int AnticipacionDias { get; set; }
        public List<string> EtiquetasSemanas { get; set; }
        public List<LOG_HorizonteInsumoBE> Insumos { get; set; }
        public List<LOG_DemandaNPBE> Detalle { get; set; }
        public List<LOG_NPNoEstimableBE> NoEstimables { get; set; }
        public int NPsProyectadas { get; set; }
        public int NPsNoEstimables { get; set; }
        public int PrendasProyectadas { get; set; }
        public int PrendasNoEstimables { get; set; }
        public int ComprarYa { get; set; }
        public int Pronto { get; set; }
        public decimal MontoSugeridoUSD { get; set; }
        public List<string> Clientes { get; set; }

        public LOG_HorizonteBE()
        {
            EtiquetasSemanas = new List<string>();
            Insumos = new List<LOG_HorizonteInsumoBE>();
            Detalle = new List<LOG_DemandaNPBE>();
            NoEstimables = new List<LOG_NPNoEstimableBE>();
            Clientes = new List<string>();
        }
    }

    [Serializable]
    public class LOG_ConsumoMesBE
    {
        public string Mes { get; set; }
        public string CodInsumo { get; set; }
        public string Descripcion { get; set; }
        public decimal KgProduccion { get; set; }
        public decimal KgDesarrollo { get; set; }
        public decimal PrecioUltCompra { get; set; }
        public string Moneda { get; set; }
        public decimal Monto { get; set; }
    }

    /// <summary>
    /// Gramos de pasta por prenda agrupados por técnica o por cliente.
    /// </summary>
    [Serializable]
    public class LOG_GramosPrendaBE
    {
        public string Grupo { get; set; }
        public int Formulas { get; set; }
        public decimal Prendas { get; set; }
        public decimal Kg { get; set; }
        public decimal GramosPorPrenda { get; set; }
    }

    [Serializable]
    public class LOG_ConsumoRealBE
    {
        public List<LOG_ConsumoMesBE> PorMes { get; set; }
        public List<LOG_GramosPrendaBE> PorTecnica { get; set; }
        public List<LOG_GramosPrendaBE> PorCliente { get; set; }

        public LOG_ConsumoRealBE()
        {
            PorMes = new List<LOG_ConsumoMesBE>();
            PorTecnica = new List<LOG_GramosPrendaBE>();
            PorCliente = new List<LOG_GramosPrendaBE>();
        }
    }

    [Serializable]
    public class LOG_RecetaFormulaDetBE
    {
        public int IdFormula { get; set; }
        public string NP { get; set; }
        public string Cliente { get; set; }
        public string EstiloPropio { get; set; }
        public string Item { get; set; }
        public string Combo { get; set; }
        public string Tecnica { get; set; }
        public string FechaCreacion { get; set; }
        public int IdRecetas { get; set; }
        public string Criterio { get; set; }
        public string CodInsumo { get; set; }
        public string Descripcion { get; set; }
        public decimal PctFormula { get; set; }
        public decimal PctReceta { get; set; }
        public decimal Desviacion { get; set; }         // puntos porcentuales (fórmula - receta)
        public bool EnFormula { get; set; }
        public bool EnReceta { get; set; }
        public string Estado { get; set; }
    }

    [Serializable]
    public class LOG_RecetaFormulaInsumoBE
    {
        public string CodInsumo { get; set; }
        public string Descripcion { get; set; }
        public int Pares { get; set; }
        public decimal DesviacionPromedio { get; set; }  // promedio de |desviación|
        public int AgregadoEnFormula { get; set; }
        public int NoUsadoEnFormula { get; set; }
    }

    [Serializable]
    public class LOG_RecetaFormulaBE
    {
        public int TotalFormulas { get; set; }
        public int FormulasConReceta { get; set; }
        public int TotalRecetas { get; set; }
        public int RecetasConFormula { get; set; }
        public List<LOG_RecetaFormulaDetBE> Detalle { get; set; }
        public List<LOG_RecetaFormulaInsumoBE> Ranking { get; set; }

        public LOG_RecetaFormulaBE()
        {
            Detalle = new List<LOG_RecetaFormulaDetBE>();
            Ranking = new List<LOG_RecetaFormulaInsumoBE>();
        }
    }
}
