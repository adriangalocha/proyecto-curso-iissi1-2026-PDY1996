DELIMITER //
-- Trigger 1. Límite de 3 avales por inquilino (Diagrama RN01) y prevención de auto-aval (R.N.10)
CREATE OR REPLACE TRIGGER tValidarAvalInquilino
BEFORE INSERT ON Avales
FOR EACH ROW
BEGIN
    DECLARE vNumAvales INT;
    DECLARE vDniInquilino VARCHAR(15);

    -- Comprobar R.N.10: El DNI del avalista no puede coincidir con el del inquilino
    SELECT dni INTO vDniInquilino
    FROM Usuarios
    WHERE id = NEW.inquilinoId;

    IF vDniInquilino = NEW.dni THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (R.N.10): El DNI del avalista no puede coincidir con el del inquilino.';
    END IF;

    -- Comprobar Diagrama RN01: Máximo 3 avales por inquilino
    SELECT COUNT(*) INTO vNumAvales
    FROM Avales
    WHERE inquilinoId = NEW.inquilinoId;

    IF vNumAvales >= 3 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (RN01): Un inquilino puede tener un máximo de 3 avales.';
    END IF;
END //
DELIMITER ;

-- Trigger 2. Evitar solapamiento temporal de contratos en una misma habitación (R.N.02)
-- y validar límites legales de fianza entre 1 y 3 mensualidades (R.N.13)
DELIMITER //
CREATE OR REPLACE TRIGGER tValidarInsercionContrato
BEFORE INSERT ON Contratos
FOR EACH ROW
BEGIN
    DECLARE vSolapamientos INT;
    DECLARE vPrecioHabitacion DECIMAL(8, 2);

    -- R.N.02: Solapamiento temporal
    SELECT COUNT(*) INTO vSolapamientos
    FROM Contratos
    WHERE habitacionId = NEW.habitacionId
      AND (NEW.fechaInicio <= fechaFinal AND NEW.fechaFinal >= fechaInicio);

    IF vSolapamientos > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (R.N.02): La habitación ya tiene un contrato reservado o activo en esas fechas.';
    END IF;

    -- R.N.13: Fianza entre 1 y 3 mensualidades
    SELECT precio INTO vPrecioHabitacion
    FROM Habitaciones
    WHERE id = NEW.habitacionId;

    IF NEW.fianza < vPrecioHabitacion OR NEW.fianza > (vPrecioHabitacion * 3) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (R.N.13): La fianza debe estar comprendida entre 1 y 3 mensualidades de la habitación.';
    END IF;
END //
DELIMITER ;

-- T3. Control de aforo físico al añadir habitaciones a una vivienda (R.N.03)
-- Impide que la suma de plazas de las habitaciones supere la 'capacidadTotal' de la vivienda
DELIMITER //
CREATE OR REPLACE TRIGGER tControlarAforoHabitaciones
BEFORE INSERT ON Habitaciones
FOR EACH ROW
BEGIN
    DECLARE vCapacidadVivienda INT;
    DECLARE vPlazasActuales INT;

    SELECT capacidadTotal INTO vCapacidadVivienda
    FROM Viviendas
    WHERE id = NEW.viviendaId;

    SELECT COALESCE(SUM(plazas), 0) INTO vPlazasActuales
    FROM Habitaciones
    WHERE viviendaId = NEW.viviendaId;

    IF (vPlazasActuales + NEW.plazas) > vCapacidadVivienda THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (R.N.03): Las plazas totales de las habitaciones superan la capacidadTotal de la vivienda.';
    END IF;
END //
DELIMITER ;

-- T4. Reparto automático de Gastos entre los contratos activos al registrar una factura (Diagrama RN03 / R.N.16 / R.N.18)
-- Incluye hermetismo matemático (ajuste de céntimos) ejecutado directamente sin CALL
DELIMITER //
CREATE OR REPLACE TRIGGER tRepartirGastoAutomatico
AFTER INSERT ON Gastos
FOR EACH ROW
BEGIN
    DECLARE vNumContratos INT;
    DECLARE vCuotaBase DECIMAL(10, 2);
    DECLARE vAjusteCentimos DECIMAL(10, 2);
    DECLARE vPrimerContratoId INT;

    SELECT COUNT(C.id) INTO vNumContratos
    FROM Contratos C
    JOIN Habitaciones H ON C.habitacionId = H.id
    WHERE H.viviendaId = NEW.viviendaId
      AND NEW.fechaEmision BETWEEN C.fechaInicio AND C.fechaFinal;

    IF vNumContratos = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (R.N.18): No hay contratos vigentes en la vivienda en la fecha del gasto.';
    END IF;

    SET vCuotaBase = ROUND(NEW.importe / vNumContratos, 2);
    SET vAjusteCentimos = NEW.importe - (vCuotaBase * vNumContratos);

    INSERT INTO Liquidaciones (contratoId, gastoId, consignado, importeRecaudado)
    SELECT C.id, NEW.id, vCuotaBase, 0.00
    FROM Contratos C
    JOIN Habitaciones H ON C.habitacionId = H.id
    WHERE H.viviendaId = NEW.viviendaId
      AND NEW.fechaEmision BETWEEN C.fechaInicio AND C.fechaFinal;

    IF vAjusteCentimos <> 0.00 THEN
        SELECT MIN(contratoId) INTO vPrimerContratoId
        FROM Liquidaciones
        WHERE gastoId = NEW.id;

        UPDATE Liquidaciones
        SET consignado = consignado + vAjusteCentimos
        WHERE gastoId = NEW.id AND contratoId = vPrimerContratoId;
    END IF;
END //
DELIMITER ;

-- T5. Impedir que un inquilino con liquidaciones pendientes firme un nuevo contrato (Diagrama RN02 / R.N.19)
DELIMITER //
CREATE OR REPLACE TRIGGER tBloquearContratoInquilinoMoroso
BEFORE INSERT ON InquilinosContratos
FOR EACH ROW
BEGIN
    DECLARE vDeudaTotal DECIMAL(10, 2);

    SELECT COALESCE(SUM(L.consignado - L.importeRecaudado), 0.00) INTO vDeudaTotal
    FROM Liquidaciones L
    JOIN InquilinosContratos IC ON L.contratoId = IC.contratoId
    WHERE IC.inquilinoId = NEW.inquilinoId;

    IF vDeudaTotal > 0.00 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error (RN02/R.N.19): El inquilino tiene liquidaciones pendientes de pago y no puede firmar nuevos contratos.';
    END IF;
END //
DELIMITER ;