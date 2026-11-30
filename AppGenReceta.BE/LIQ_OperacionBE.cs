using System;
using System.Collections.Generic;

namespace AppGenReceta.BE
{
    /// <summary>
    /// Entidad que representa una Operación (Consumo, Merma, Devolucion, Ingreso)
    /// </summary>
    [Serializable]
    public class LIQ_OperacionBE
    {
        public string NP { get; set; }
        public string CodInsumo { get; set; }
        public string TipoOperacion { get; set; }
        public decimal Cantidad { get; set; }
        public string Motivo { get; set; }
        public string MermaReutilizada { get; set; }
        public string Usuario { get; set; }
        public string FuenteConsumo { get; set; }
        public string NombreColor { get; set; }
        public int? IdVisita { get; set; }
        public int? IdFormula { get; set; }
    }

    /// <summary>
    /// Entidad para representar una Merma Reutilizable en Stock
    /// </summary>
    [Serializable]
    public class LIQ_MermaStockBE
    {
        public string Codigo { get; set; }
        public string Descripcion { get; set; }
        public string Tecnica { get; set; }
        public string NPOrigen { get; set; }
        public string FechaGeneracion { get; set; }
        public string FechaVencimiento { get; set; }
        public decimal CantidadDisponible { get; set; }
        public string UM { get; set; }
        public string Estado { get; set; }
    }
    [Serializable]
    public class LIQ_MermaHistoricoBE
    {
        public int IdMermaColor { get; set; }
        public string CodigoMerma { get; set; }
        public decimal Cantidad { get; set; }
        public string FechaVencimiento { get; set; }
        public string FechaRegistro { get; set; }
        public string UsuarioRegistro { get; set; }
        public string EstadoIndicador { get; set; }
    }
    [Serializable]
    public class LIQ_AjusteHistoricoBE
    {
        public int IdAjuste { get; set; }
        public decimal Cantidad { get; set; }
        public string Motivo { get; set; }
        public string Fuente { get; set; }
        public string FechaRegistro { get; set; }
        public string UsuarioRegistro { get; set; }
    }

    /// <summary>
    /// Entidad ligera para cargar el menú lateral
    /// </summary>
    [Serializable]
    public class LIQ_MenuNP_BE
    {
        public int IdFormula { get; set; }
        public string NP { get; set; }
        public string Item { get; set; }
        public string Combo { get; set; }
        public string Cliente { get; set; }
        public string Estilo { get; set; }
        public string Temporada { get; set; }
        public string EstiloPropio { get; set; }
        public string Estado { get; set; }
        public string Creacion { get; set; }
        public string Cierre { get; set; }
        /// <summary>NP del grupo de la fórmula (vacío si solo tiene su NP).</summary>
        public List<NPGrupoBE> GrupoNP { get; set; }
    }

    /// <summary>
    /// Entidades de lectura (DTO) estructuradas para enviar JSON agrupado a la Vista
    /// </summary>
    [Serializable]
    public class LIQ_LiquidacionConsolidadaBE
    {
        public int IdFormula { get; set; }
        public string NP { get; set; }
        public string Item { get; set; }
        public string Combo { get; set; }
        public string Cliente { get; set; }
        public string Estilo { get; set; }
        public string Temporada { get; set; }
        public string EstiloPropio { get; set; }
        public string Estado { get; set; }
        public string Creacion { get; set; }
        public string Cierre { get; set; }
        public List<LIQ_LiquidacionColorBE> Colores { get; set; }

        public LIQ_LiquidacionConsolidadaBE()
        {
            Colores = new List<LIQ_LiquidacionColorBE>();
        }
    }

    [Serializable]
    public class LIQ_LiquidacionColorBE
    {
        public string Pantone { get; set; }
        public bool BloqueoMerma { get; set; }
        public List<LIQ_LiquidacionInsumoBE> Insumos { get; set; }

        public LIQ_LiquidacionColorBE()
        {
            Insumos = new List<LIQ_LiquidacionInsumoBE>();
        }
    }

    [Serializable]
    public class LIQ_LiquidacionInsumoBE
    {
        public string Codigo { get; set; }
        public string Nombre { get; set; }
        public string Tecnica { get; set; }
        public string UM { get; set; }
        public decimal Requerido { get; set; }
        public decimal Consumido { get; set; }
        public decimal ConsumidoInicial { get; set; }
        public decimal ConsumidoSolicitud { get; set; }
        public decimal ConsumidoTotal { get; set; }
        
        public decimal AjusteInicial { get; set; }
        public decimal AjusteSolicitud { get; set; }
        public decimal AjusteTotal { get; set; }
        
        public decimal SaldoInicial { get; set; }
        public decimal SaldoSolicitud { get; set; }
        public decimal SaldoTotal { get; set; }

        public decimal Devuelto { get; set; }
        public decimal DevueltoCentral { get; set; }
        public decimal DevueltoOperativo { get; set; }
        public decimal Merma { get; set; }
        public decimal Ajuste { get; set; }
        public decimal Saldo { get; set; }
        public string LoteVenc { get; set; }
        
        public decimal StockRecibido { get; set; }
        public decimal StockOperativo { get; set; }
        public decimal StockTotal { get; set; }
        
        public decimal StockRecibidoGlobal { get; set; }
        public decimal StockOperativoGlobal { get; set; }
        public decimal ConsumidoSolicitudGlobal { get; set; }
        public decimal AjusteSolicitudGlobal { get; set; }
        
        public string Trazabilidad { get; set; }
        public bool BloqueoAjuste { get; set; }
    }

    [Serializable]
    public class LIQ_SaldosPopupBE
    {
        public decimal StockInicial { get; set; }
        public decimal StockSolicitud { get; set; }
        public decimal StockTotal { get; set; }
        public decimal StockGlobal { get; set; }
        public List<LIQ_OperacionDetalleBE> HistorialConsumo { get; set; } = new List<LIQ_OperacionDetalleBE>();
    }

    [Serializable]
    public class LIQ_OperacionDetalleBE
    {
        public int IdOperacion { get; set; }
        public string Fecha { get; set; }
        public string Usuario { get; set; }
        public string Fuente { get; set; }
        public decimal Cantidad { get; set; }
        /// <summary>Motivo del movimiento (incluye "[Cálculo: ...]" si la cantidad se ingresó como suma/resta).</summary>
        public string Motivo { get; set; }
        /// <summary>'Consumo' (producción) o 'Consumo Desarrollo' (laboratorio). Solo 'Consumo' de la fórmula se puede anular.</summary>
        public string TipoOperacion { get; set; }
        /// <summary>Fórmula (liquidación) a la que pertenece el consumo; null en movimientos históricos o de Desarrollo.</summary>
        public int? IdFormula { get; set; }
        public string NombreColor { get; set; }
    }

    [Serializable]
    public class LIQ_HistorialUsoMermaBE
    {
        public string Fecha { get; set; }
        public string Usuario { get; set; }
        public string Fuente { get; set; }
        public string NP { get; set; }
        public decimal Cantidad { get; set; }
        public string Motivo { get; set; }
        public string TipoOperacion { get; set; }
    }

    [Serializable]
    public class LIQ_NPPendienteBE
    {
        public string NP { get; set; }
        public string Cliente { get; set; }
        public string Temporada { get; set; }
        public string Estilo { get; set; }
        public string EstiloPropio { get; set; }
    }

    [Serializable]
    public class LIQ_MermaColorRegistroBE
    {
        public int? IdFormula { get; set; }
        public string NP { get; set; }
        public string NombreColor { get; set; }
        public decimal Gramos { get; set; }
        public string FechaVencimiento { get; set; }
    }

    /// <summary>
    /// Condiciones de eliminación de una fórmula (pantalla Fórmulas de Producción)
    /// </summary>
    [Serializable]
    public class LIQ_EstadoEliminacionBE
    {
        public int IdFormula { get; set; }
        public bool EnOperacion { get; set; }
        public bool TieneMovimientos { get; set; }
        public bool RetiradaOperacion { get; set; }
    }

    /// <summary>
    /// Previsualización de "Retirar de Operaciones": motivo de bloqueo (null = se puede),
    /// consumos que se anularán y NP del grupo de la fórmula.
    /// </summary>
    [Serializable]
    public class LIQ_RetiroPreviewBE
    {
        public string Bloqueo { get; set; }
        public List<LIQ_RetiroConsumoBE> Consumos { get; set; }
        public List<string> NPsGrupo { get; set; }

        public LIQ_RetiroPreviewBE()
        {
            Consumos = new List<LIQ_RetiroConsumoBE>();
            NPsGrupo = new List<string>();
        }
    }

    [Serializable]
    public class LIQ_RetiroConsumoBE
    {
        public int IdOperacion { get; set; }
        public string CodInsumo { get; set; }
        public string Descripcion { get; set; }
        public string NombreColor { get; set; }
        public decimal Cantidad { get; set; }
        public string FuenteConsumo { get; set; }
        public string MermaReutilizada { get; set; }
        public string FechaRegistro { get; set; }
        public string UsuarioRegistro { get; set; }
    }

    /// <summary>
    /// Resultado de una transición de estado en la máquina de estados de la NP
    /// </summary>
    [Serializable]
    public class LIQ_TransicionResultadoBE
    {
        public bool Exito { get; set; }
        public string Mensaje { get; set; }
    }
}
