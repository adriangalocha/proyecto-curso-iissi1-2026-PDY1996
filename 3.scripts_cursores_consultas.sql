-- Vista auxiliar para simplificar el acceso al atributo derivado '/estado'
CREATE OR REPLACE VIEW vContratosDetallados AS
SELECT 
    contratos.id AS contratoId,
    viviendas.id AS viviendaId,
    viviendas.direccion AS vivienda,
    habitaciones.id AS habitacionId,
    habitaciones.codigo AS habitacion,
    habitaciones.precio AS precioMensual,
    contratos.fechaInicio,
    contratos.fechaFinal,
    contratos.fianza,
    fEstadoContrato(contratos.id) AS estado,
    fDeudaPendienteContrato(contratos.id) AS deudaPendiente
FROM Contratos
JOIN Habitaciones ON contratos.habitacionId = habitaciones.id
JOIN Viviendas ON habitaciones.viviendaId = viviendas.id;

-- 10 CONSULTAS COMPLEJAS
-- C1 (R.F.12.02 / R.N.19): Ranking de morosidad: inquilinos con liquidaciones pendientes,
-- número de recibos sin saldar, deuda total y total abonado hasta la fecha.
SELECT 
    usuario.dni,
    CONCAT(U.nombre, ' ', U.apellido) AS inquilino,
    usuario.email,
    inquilino.estatus,
    COUNT(liquidaciones.id) AS recibosPendientes,
    SUM(liquidaciones.consignado) AS totalConsignado,
    SUM(liquidaciones.importeRecaudado) AS totalPagado,
    SUM(liquidaciones.consignado - liquidaciones.importeRecaudado) AS deudaPendiente
FROM Usuarios
JOIN Inquilinos ON usuarios.id = inquilinos.id
JOIN InquilinosContratos ON inquilinos.id = inquilinosContrato.inquilinoId
JOIN Contratos ON inquilinosContrato.contratoId = contratos.id
JOIN Liquidaciones ON contratos.id = liquidaciones.contratoId
WHERE liquidaciones.importeRecaudado < liquidaciones.consignado
GROUP BY usuarios.id, usuarios.dni, usuarios.nombre, usuarios.apellido, usuarios.email, inquilinos.estatus
HAVING deudaPendiente > 0
ORDER BY deudaPendiente DESC;

-- C2 (R.F.11.02 / R.N.16): Auditoría de hermetismo matemático de gastos por vivienda,
-- comparando la suma real de facturas frente a la suma consignada en liquidaciones.
SELECT 
    Viviendas.codigoFiscal,
    Viviendas.direccion,
    COUNT(DISTINCT Gastos.id) AS totalFacturas,
    COALESCE(SUM(Gastos.importe), 0.00) AS sumaFacturasEmitidas,
    COALESCE(SUM(LiqAgrupadas.totalRepartido), 0.00) AS sumaConsignadaLiquidaciones,
    (COALESCE(SUM(Gastos.importe), 0.00) - COALESCE(SUM(LiqAgrupadas.totalRepartido), 0.00)) AS descuadre
FROM Viviendas
LEFT JOIN Gastos ON Viviendas.id = Gastos.viviendaId
LEFT JOIN (
    SELECT liquidaciones.gastoId, SUM(liquidaciones.consignado) AS totalRepartido
    FROM Liquidaciones
    GROUP BY liquidaciones.gastoId
) LiqAgrupadas ON Gastos.id = LiqAgrupadas.gastoId
GROUP BY Viviendas.id, Viviendas.codigoFiscal, Viviendas.direccion
ORDER BY sumaFacturasEmitidas DESC;

-- C3 (R.N.03): Auditoría de integridad estructural de viviendas: detecta viviendas cuya
-- 'capacidadTotal' declarada no coincide con la suma de plazas de sus habitaciones.
SELECT 
    viviendas.id,
    viviendas.codigoFiscal,
    viviendas.direccion,
    viviendas.capacidadTotal AS aforoDeclarado,
    COALESCE(SUM(habitaciones.plazas), 0) AS sumaPlazasHabitaciones,
    (viviendas.capacidadTotal - COALESCE(SUM(habitaciones.plazas), 0)) AS diferenciaAforo
FROM Viviendas
LEFT JOIN Habitaciones ON viviendas.id = habitaciones.viviendaId
GROUP BY viviendas.id, viviendas.codigoFiscal, viviendas.direccion, viviendas.capacidadTotal
HAVING aforoDeclarado != sumaPlazasHabitaciones;

-- C4 (R.F.08.02 / R.N.02): Habitaciones disponibles hoy cuyo precio está por debajo
-- de la media de precios de las habitaciones de su misma vivienda (subconsulta correlacionada).
SELECT 
    viviendas.direccion,
    habitaciones.codigo AS habitacion,
    habitaciones.plazas,
    habitaciones.precio,
    (SELECT ROUND(AVG(H2.precio), 2) 
     FROM Habitaciones H2
     WHERE H2.viviendaId = habitaciones.viviendaId) AS precioMedioVivienda
FROM Habitaciones
JOIN Viviendas ON habitaciones.viviendaId = viviendas.id
WHERE fHabitacionDisponible(habitaciones.id, CURDATE(), CURDATE()) = TRUE
  AND habitaciones.precio <= (
      SELECT AVG(H2.precio)
      FROM Habitaciones H2
      WHERE H2.viviendaId = habitaciones.viviendaId
  )
ORDER BY habitaciones.precio ASC;

-- C5 (R.N.09 / R.N.23): Inquilinos con contrato activo que NO tienen ingresos propios (ingreso = 0)
-- y tampoco tienen ningún avalista registrado (detección de irregularidades con NOT EXISTS).
SELECT 
    usuarios.dni,
    CONCAT(usuarios.nombre, ' ', usuarios.apellido) AS inquilino,
    usuarios.telefono,
    inquilinos.estatus,
    inquilinos.ingreso
FROM Usuarios
JOIN Inquilinos ON usuarios.id = inquilinos.id
WHERE inquilinos.ingreso = 0.00
  AND EXISTS (
      SELECT *
      FROM InquilinosContratos IC
      JOIN Contratos ON IC.contratoId = contratos.id
      WHERE IC.inquilinoId = inquilinos.id
        AND fEstadoContrato(contratos.id) = 'activo'
  )
  AND NOT EXISTS (
      SELECT *
      FROM Avales
      WHERE avales.inquilinoId = inquilinos.id
  );

-- C6 (R.N.11): Evaluación de solvencia de avalistas frente al alquiler que respaldan:
-- lista avales cuyos ingresos no alcanzan el triple del precio de la habitación alquilada.
SELECT 
    avales.dni as dniAvalista,
    avales.nombre AS avalista,
    avales.ingresos AS ingresosAvalista,
    CONCAT(usuarios.nombre, ' ', usuarios.apellido) AS inquilinoAvalado,
    habitaciones.codigo AS habitacion,
    habitaciones.precio AS precioHabitacion,
    (habitaciones.precio * 3) AS minimoExigido
FROM Avales
JOIN Inquilinos ON avales.inquilinoId = inquilinos.id
JOIN Usuarios ON inquilinos.id = usuarios.id
JOIN InquilinosContratos IC ON inquilinos.id = IC.inquilinoId
JOIN Contratos ON IC.contratoId = contratos.id
JOIN Habitaciones ON contratos.habitacionId = habitaciones.id
WHERE fEstadoContrato(contratos.id) IN ('reservado', 'activo')
  AND avales.ingresos < (habitaciones.precio * 3);

-- C7 (R.F.09.02): Rentabilidad e ingresos mensuales estimados por vivienda según ocupación actual,
-- mostrando porcentaje de ocupación y recaudación mensual activa frente al potencial máximo.
SELECT 
    viviendas.id AS viviendaId,
    viviendas.direccion,
    COUNT(DISTINCT habitaciones.id) AS numHabitaciones,
    SUM(habitaciones.precio) AS ingresoPotencialMensual,
    COALESCE(SUM(CASE WHEN fEstadoContrato(contratos.id) = 'activo' THEN habitaciones.precio ELSE 0 END), 0.00) AS ingresoRealMensual,
    fPorcentajeOcupacionVivienda(viviendas.id) AS porcentajeOcupacion
FROM Viviendas
JOIN Habitaciones ON viviendas.id = habitaciones.viviendaId
LEFT JOIN Contratos ON habitaciones.id = contratos.habitacionId
GROUP BY viviendas.id, viviendas.direccion
ORDER BY ingresoRealMensual DESC;

-- C8 (R.N.14 / R.N.19): Contratos con mayor carga de gastos acumulados frente a la fianza depositada,
-- filtrando aquellos cuya deuda pendiente ya supera el 50% de la fianza.
SELECT 
    viviendas.direccion,
    habitaciones.codigo AS habitacion,
    CONCAT(usuarios.nombre, ' ', usuarios.apellido) AS inquilino,
    contratos.fianza,
    fDeudaPendienteContrato(contratos.id) AS deudaActual,
    ROUND((fDeudaPendienteContrato(contratos.id) / NULLIF(contratos.fianza, 0)) * 100, 2) AS porcentajeFianzaComprometido
FROM Contratos
JOIN Habitaciones ON contratos.habitacionId = habitaciones.id
JOIN Viviendas ON habitaciones.viviendaId = viviendas.id
JOIN InquilinosContratos IC ON contratos.id = IC.contratoId
JOIN Usuarios ON IC.inquilinoId = usuarios.id
WHERE fDeudaPendienteContrato(contratos.id) > (contratos.fianza * 0.5)
ORDER BY porcentajeFianzaComprometido DESC;

-- C9 (R.N.22): Contratos compartidos (más de un inquilino firmante) y verificación de que
-- la habitación tiene al menos tantas plazas como firmantes.
SELECT 
    contratos.id AS contratoId,
    viviendas.direccion,
    habitaciones.codigo AS habitacion,
    habitaciones.plazas AS plazasHabitacion,
    COUNT(IC.inquilinoId) AS numFirmantes,
    GROUP_CONCAT(CONCAT(usuarios.nombre, ' ', usuarios.apellido) SEPARATOR ', ') AS inquilinosFirmantes
FROM Contratos
JOIN Habitaciones ON contratos.habitacionId = habitaciones.id
JOIN Viviendas ON habitaciones.viviendaId = viviendas.id
JOIN InquilinosContratos IC ON contratos.id = IC.contratoId
JOIN Usuarios ON IC.inquilinoId = usuarios.id
GROUP BY contratos.id, viviendas.direccion, habitaciones.codigo, habitaciones.plazas
HAVING numFirmantes > 1 OR numFirmantes > habitaciones.plazas;

-- C10 (R.F.11.02): Histórico de gastos vencidos no cobrados al 100%, indicando días de demora
-- desde su 'fechaVencimiento' y el importe pendiente de recuperación.
SELECT 
    gastos.id AS gastoId,
    viviendas.direccion,
    gastos.fechaEmision,
    gastos.fechaVencimiento,
    DATEDIFF(CURDATE(), gastos.fechaVencimiento) AS diasVencido,
    gastos.importe AS importeTotal,
    SUM(liquidaciones.importeRecaudado) AS recaudado,
    SUM(liquidaciones.consignado - liquidaciones.importeRecaudado) AS pendienteCobro
FROM Gastos
JOIN Viviendas ON gastos.viviendaId = viviendas.id
JOIN Liquidaciones ON gastos.id = liquidaciones.gastoId
WHERE gastos.fechaVencimiento < CURDATE()
GROUP BY gastos.id, viviendas.direccion, gastos.fechaEmision, gastos.fechaVencimiento, gastos.importe
HAVING pendienteCobro > 0
ORDER BY diasVencido DESC;
 
DELIMITER //
CREATE OR REPLACE PROCEDURE pAuditoriaCierreContratos()
BEGIN
    DECLARE vFinCursor BOOLEAN DEFAULT FALSE;
    DECLARE vContratoId INT;
    DECLARE vHabitacion VARCHAR(20);
    DECLARE vDireccion VARCHAR(150);
    DECLARE vFechaFinal DATE;
    DECLARE vDeuda DECIMAL(10, 2);

    DECLARE cContratosVencidos CURSOR FOR
        SELECT C.id, H.codigo, V.direccion, C.fechaFinal
        FROM Contratos C
        JOIN Habitaciones H ON C.habitacionId = H.id
        JOIN Viviendas V ON H.viviendaId = V.id
        WHERE C.fechaFinal < CURDATE();

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET vFinCursor = TRUE;

    DROP TEMPORARY TABLE IF EXISTS tmpInformeContratos;
    CREATE TEMPORARY TABLE tmpInformeContratos (
        contratoId INT,
        vivienda VARCHAR(150),
        habitacion VARCHAR(20),
        fechaFinal DATE,
        deudaPendiente DECIMAL(10, 2),
        estadoActual VARCHAR(20),
        observacion VARCHAR(120)
    );

    OPEN cContratosVencidos;

    bucleLectura: LOOP
        FETCH cContratosVencidos INTO vContratoId, vHabitacion, vDireccion, vFechaFinal;

        IF vFinCursor THEN
            LEAVE bucleLectura;
        END IF;

        SET vDeuda = fDeudaPendienteContrato(vContratoId);

        IF vDeuda > 0 THEN
            INSERT INTO tmpInformeContratos VALUES (
                vContratoId, vDireccion, vHabitacion, vFechaFinal, vDeuda, 'activo',
                'BLOQUEADO (R.N.19): Contrato vencido con liquidaciones pendientes.'
            );
        ELSE
            INSERT INTO tmpInformeContratos VALUES (
                vContratoId, vDireccion, vHabitacion, vFechaFinal, vDeuda, 'finalizado',
                'CORRECTO: Sin deudas pendientes, contrato finalizado.'
            );
        END IF;
    END LOOP;

    CLOSE cContratosVencidos;

    SELECT * FROM tmpInformeContratos;
    DROP TEMPORARY TABLE IF EXISTS tmpInformeContratos;
END //

DELIMITER ;