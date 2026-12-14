-- 5 FUNCIONES
-- F1. Deuda pendiente total de un contrato concreto
DELIMITER //
CREATE OR REPLACE FUNCTION fDeudaPendienteContrato(pContratoId INT)
RETURNS DECIMAL(10, 2)
BEGIN
    RETURN (
        SELECT COALESCE(SUM(consignado - importeRecaudado), 0.00)
        FROM Liquidaciones
        WHERE contratoId = pContratoId
    );
END //
DELIMITER ;

-- F2. Atributo derivado '/estado' del contrato ('reservado', 'activo', 'finalizado')
-- Aplica R.N.19 (bloqueo de finalización por morosidad)
DELIMITER //
CREATE OR REPLACE FUNCTION fEstadoContrato(pContratoId INT)
RETURNS VARCHAR(20)
BEGIN
    DECLARE vInicio DATE;
    DECLARE vFinal DATE;

    SELECT fechaInicio, fechaFinal INTO vInicio, vFinal
    FROM Contratos
    WHERE id = pContratoId;

    IF vInicio IS NULL THEN
        RETURN NULL;
    END IF;

    IF CURDATE() < vInicio THEN
        RETURN 'reservado';
    ELSEIF CURDATE() <= vFinal THEN
        RETURN 'activo';
    ELSE
        IF fDeudaPendienteContrato(pContratoId) = 0.00 THEN
            RETURN 'finalizado';
        ELSE
            RETURN 'activo';
        END IF;
    END IF;
END //
DELIMITER ;

-- F3. Comprueba disponibilidad de una habitación en un rango de fechas (R.N.02)
DELIMITER //
CREATE OR REPLACE FUNCTION fHabitacionDisponible(
    pHabitacionId INT,
    pFechaInicio DATE,
    pFechaFinal DATE
)
RETURNS BOOLEAN
BEGIN
    DECLARE vSolapamientos INT;

    SELECT COUNT(*) INTO vSolapamientos
    FROM Contratos
    WHERE habitacionId = pHabitacionId
      AND fEstadoContrato(id) IN ('reservado', 'activo')
      AND (pFechaInicio <= fechaFinal AND pFechaFinal >= fechaInicio);

    RETURN (vSolapamientos = 0);
END //
DELIMITER ;

-- F4. Calcula la solvencia total (ingresos propios + suma de avales) de un inquilino (R.N.11 / R.N.23)
DELIMITER //
CREATE OR REPLACE FUNCTION fSolvenciaTotalInquilino(pInquilinoId INT)
RETURNS DECIMAL(10, 2)
BEGIN
    DECLARE vIngresoPropio DECIMAL(10, 2);
    DECLARE vIngresoAvales DECIMAL(10, 2);

    SELECT COALESCE(ingreso, 0.00) INTO vIngresoPropio
    FROM Inquilinos
    WHERE id = pInquilinoId;

    SELECT COALESCE(SUM(ingresos), 0.00) INTO vIngresoAvales
    FROM Avales
    WHERE inquilinoId = pInquilinoId;

    RETURN (vIngresoPropio + vIngresoAvales);
END //
DELIMITER ;

-- F5. Calcula el porcentaje de ocupación actual de una vivienda (0.00 a 100.00)
DELIMITER //
CREATE OR REPLACE FUNCTION fPorcentajeOcupacionVivienda(pViviendaId INT)
RETURNS DECIMAL(5, 2)
BEGIN
    DECLARE vCapacidad INT;
    DECLARE vPlazasOcupadas INT;

    SELECT capacidadTotal INTO vCapacidad
    FROM Viviendas
    WHERE id = pViviendaId;

    IF vCapacidad IS NULL OR vCapacidad = 0 THEN
        RETURN 0.00;
    END IF;

    SELECT COALESCE(SUM(H.plazas), 0) INTO vPlazasOcupadas
    FROM Habitaciones H
    JOIN Contratos C ON H.id = C.habitacionId
    WHERE H.viviendaId = pViviendaId
      AND fEstadoContrato(C.id) = 'activo';

    RETURN ROUND((vPlazasOcupadas / vCapacidad) * 100, 2);
END //
DELIMITER ;

-- 5 PROCEDIMIENTOS ALMACENADOS
-- P1. Repartir un Gasto entre los contratos vigentes en la fecha de emisión (R.N.16, R.N.18)
DELIMITER //
CREATE OR REPLACE PROCEDURE pRepartirGasto(pGastoId INT)
BEGIN
    DECLARE vViviendaId INT;
    DECLARE vImporteTotal DECIMAL(10, 2);
    DECLARE vFechaEmision DATE;
    DECLARE vNumContratos INT;
    DECLARE vCuotaBase DECIMAL(10, 2);
    DECLARE vAjusteCentimos DECIMAL(10, 2);
    DECLARE vPrimerContratoId INT;

    SELECT viviendaId, importe, fechaEmision
    INTO vViviendaId, vImporteTotal, vFechaEmision
    FROM Gastos
    WHERE id = pGastoId;

    SELECT COUNT(C.id) INTO vNumContratos
    FROM Contratos C
    JOIN Habitaciones H ON C.habitacionId = H.id
    WHERE H.viviendaId = vViviendaId
      AND (vFechaEmision BETWEEN C.fechaInicio AND C.fechaFinal);

    IF vNumContratos = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (R.N.18): No hay contratos vigentes en la vivienda en la fecha del gasto.';
    END IF;

    SET vCuotaBase = ROUND(vImporteTotal / vNumContratos, 2);
    SET vAjusteCentimos = vImporteTotal - (vCuotaBase * vNumContratos);

    INSERT INTO Liquidaciones (contratoId, gastoId, consignado, importeRecaudado)
    SELECT C.id, pGastoId, vCuotaBase, 0.00
    FROM Contratos C
    JOIN Habitaciones H ON C.habitacionId = H.id
    WHERE H.viviendaId = vViviendaId
      AND vFechaEmision BETWEEN C.fechaInicio AND C.fechaFinal;

    IF vAjusteCentimos <> 0.00 THEN
        SELECT MIN(contratoId) INTO vPrimerContratoId
        FROM Liquidaciones
        WHERE gastoId = pGastoId;

        UPDATE Liquidaciones
        SET consignado = consignado + vAjusteCentimos
        WHERE gastoId = pGastoId AND contratoId = vPrimerContratoId;
    END IF;
END //
DELIMITER ;

-- P2. Registrar abono parcial o total sobre una liquidación (R.F.12.03)
DELIMITER //
CREATE OR REPLACE PROCEDURE pRegistrarPagoLiquidacion(
    pLiquidacionId INT,
    pCantidad DECIMAL(10, 2)
)
BEGIN
    DECLARE vConsignado DECIMAL(10, 2);
    DECLARE vRecaudadoActual DECIMAL(10, 2);

    IF pCantidad <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: El importe a abonar debe ser mayor que cero.';
    END IF;

    SELECT consignado, importeRecaudado
    INTO vConsignado, vRecaudadoActual
    FROM Liquidaciones
    WHERE id = pLiquidacionId;

    IF vConsignado IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: La liquidación indicada no existe.';
    END IF;

    IF (vRecaudadoActual + pCantidad) > vConsignado THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: El importe recaudado superaría al consignado.';
    END IF;

    UPDATE Liquidaciones
    SET importeRecaudado = importeRecaudado + pCantidad
    WHERE id = pLiquidacionId;
END //
DELIMITER ;

-- P3. Alta transaccional de Inquilino (inserta en Usuarios e Inquilinos) (R.F.03.01)
DELIMITER //
CREATE OR REPLACE PROCEDURE pInsertarInquilino(
    pDni VARCHAR(15),
    pContrasena VARCHAR(255),
    pNombre VARCHAR(64),
    pApellido VARCHAR(64),
    pEmail VARCHAR(100),
    pTelefono VARCHAR(20),
    pDocumento VARCHAR(50),
    pGenero ENUM('Masculino', 'Femenino', 'Otro'),
    pEstatus VARCHAR(50),
    pIngreso DECIMAL(10, 2)
)
BEGIN
    INSERT INTO Usuarios (dni, contrasena, nombre, apellido, email, telefono)
    VALUES (pDni, pContrasena, pNombre, pApellido, pEmail, pTelefono);

    INSERT INTO Inquilinos (id, documento, genero, estatus, ingreso)
    VALUES (LAST_INSERT_ID(), pDocumento, pGenero, pEstatus, pIngreso);
END //
DELIMITER ;

-- P4. Formalizar un Contrato y vincularlo al Inquilino validando aval/ingresos (R.F.07.01, R.N.09, R.N.23)
DELIMITER //
CREATE OR REPLACE PROCEDURE pFormalizarContrato(
    pInquilinoId INT,
    pHabitacionId INT,
    pFechaInicio DATE,
    pFechaFinal DATE,
    pFianza DECIMAL(8, 2)
)
BEGIN
    DECLARE vIngreso DECIMAL(10, 2);
    DECLARE vNumAvales INT;
    DECLARE vNuevoContratoId INT;

    SELECT ingreso INTO vIngreso FROM Inquilinos WHERE id = pInquilinoId;
    SELECT COUNT(*) INTO vNumAvales FROM Avales WHERE inquilinoId = pInquilinoId;

    -- R.N.09 y R.N.23: Si no tiene ingresos/nómina, requiere aval obligatorio
    IF (vIngreso IS NULL OR vIngreso = 0.00) AND vNumAvales = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (R.N.09/R.N.23): Inquilino sin ingresos requiere al menos un avalista.';
    END IF;

    INSERT INTO Contratos (habitacionId, fechaInicio, fechaFinal, fianza)
    VALUES (pHabitacionId, pFechaInicio, pFechaFinal, pFianza);

    SET vNuevoContratoId = LAST_INSERT_ID();

    INSERT INTO InquilinosContratos (inquilinoId, contratoId)
    VALUES (pInquilinoId, vNuevoContratoId);
END //
DELIMITER ;

-- P5. Prorrogar fecha final de un contrato verificando que no haya solapamientos posteriores (R.F.07.03, R.N.02)
DELIMITER //
CREATE OR REPLACE PROCEDURE pProrrogarContrato(
    pContratoId INT,
    pNuevaFechaFinal DATE
)
BEGIN
    DECLARE vHabitacionId INT;
    DECLARE vFechaFinalActual DATE;
    DECLARE vSolapamientos INT;

    SELECT habitacionId, fechaFinal INTO vHabitacionId, vFechaFinalActual
    FROM Contratos
    WHERE id = pContratoId;

    IF pNuevaFechaFinal <= vFechaFinalActual THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: La nueva fecha final debe ser posterior a la actual.';
    END IF;

    SELECT COUNT(*) INTO vSolapamientos
    FROM Contratos
    WHERE habitacionId = vHabitacionId
      AND id <> pContratoId
      AND (fechaInicio <= pNuevaFechaFinal AND fechaFinal > vFechaFinalActual);

    IF vSolapamientos > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (R.N.02): La prórroga solapa con otro contrato reservado o activo.';
    END IF;

    UPDATE Contratos
    SET fechaFinal = pNuevaFechaFinal
    WHERE id = pContratoId;
END //
DELIMITER ;