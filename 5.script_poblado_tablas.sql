DELETE FROM Liquidaciones;
DELETE FROM Gastos;
DELETE FROM InquilinosContratos;
DELETE FROM Contratos;
DELETE FROM Habitaciones;
DELETE FROM Viviendas;
DELETE FROM Avales;
DELETE FROM Inquilinos;
DELETE FROM Usuarios;

ALTER TABLE Usuarios AUTO_INCREMENT = 1;
ALTER TABLE Viviendas AUTO_INCREMENT = 1;
ALTER TABLE Avales AUTO_INCREMENT = 1;
ALTER TABLE Habitaciones AUTO_INCREMENT = 1;
ALTER TABLE Gastos AUTO_INCREMENT = 1;
ALTER TABLE Contratos AUTO_INCREMENT = 1;
ALTER TABLE InquilinosContratos AUTO_INCREMENT = 1;
ALTER TABLE Liquidaciones AUTO_INCREMENT = 1;


-- Inquilino 1: Estudiante con ingresos propios (no requiere aval obligatoriamente)
CALL pInsertarInquilino('11111111A', 'hash_pass_1', 'Laura', 'Gómez', 'laura@us.es', '600111111', 'MAT-2026-01', 'Femenino', 'Estudiante Grado', 650.00);

-- Inquilino 2: Estudiante sin ingresos propios (requiere avalista - R.N.09/R.N.23)
CALL pInsertarInquilino('22222222B', 'hash_pass_2', 'Carlos', 'Ruiz', 'carlos@us.es', '600222222', 'MAT-2026-02', 'Masculino', 'Estudiante Máster', 0.00);

-- Inquilino 3: Estudiante Erasmus sin ingresos (tendrá 3 avales, el máximo permitido)
CALL pInsertarInquilino('33333333C', 'hash_pass_3', 'Sophie', 'Martin', 'sophie@erasmus.eu', '600333333', 'PAS-FR-998', 'Femenino', 'Erasmus', 0.00);

-- Inquilino 4: Estudiante con contrato pasado y deudas pendientes (caso morosidad)
CALL pInsertarInquilino('44444444D', 'hash_pass_4', 'Javier', 'Torres', 'javier@us.es', '600444444', 'MAT-2025-88', 'Masculino', 'Estudiante Grado', 300.00);

-- Inquilino 5: Estudiante sin contrato aún (disponible para nuevas reservas)
CALL pInsertarInquilino('55555555E', 'hash_pass_5', 'Elena', 'Navarro', 'elena@us.es', '600555555', 'MAT-2026-15', 'Femenino', 'Estudiante Grado', 500.00);


-- Aval para Carlos (Inquilino 2) - Solvente (> 3x alquiler)
INSERT INTO Avales (inquilinoId, dni, nombre, telefono, ingresos) VALUES
(2, '99999991Z', 'Antonio Ruiz (Padre)', '611000001', 2100.00);

-- 3 Avales para Sophie (Inquilino 3) -> Deja el cupo lleno en 3/3 (RN01)
INSERT INTO Avales (inquilinoId, dni, nombre, telefono, ingresos) VALUES
(3, '99999992Y', 'Pierre Martin', '611000002', 1800.00),
(3, '99999993X', 'Claire Dubois', '611000003', 1600.00),
(3, '99999994W', 'Luc Martin', '611000004', 900.00);

-- Aval con ingresos bajos para Javier (Inquilino 4) -> Útil para detectar insolvencia en Consulta C6
INSERT INTO Avales (inquilinoId, dni, nombre, telefono, ingresos) VALUES
(4, '99999995V', 'Marta Torres', '611000005', 600.00);

INSERT INTO Viviendas (codigoFiscal, direccion, capacidadTotal) VALUES
('ES-41001-VIV01', 'Calle Reina Mercedes 14, 2ºB, Sevilla', 4), -- ID 1 (Aforo 4 plazas)
('ES-41012-VIV02', 'Avenida de la Palmera 22, 1ºA, Sevilla', 3); -- ID 2 (Aforo 3 plazas)

INSERT INTO Habitaciones (viviendaId, codigo, plazas, precio) VALUES
(1, 'H1-IND', 1, 350.00), -- ID 1
(1, 'H2-IND', 1, 320.00), -- ID 2
(1, 'H3-DOB', 2, 500.00); -- ID 3 (Habitación doble / pareja)

INSERT INTO Habitaciones (viviendaId, codigo, plazas, precio) VALUES
(2, 'A1-EXT', 1, 400.00), -- ID 4
(2, 'A2-INT', 1, 300.00); -- ID 5 (Quedará libre hoy para probar Consulta C4)


-- Contrato 1 (ACTIVO): Laura (Inquilino 1) en Habitación 1 (350€, fianza 350€ = 1 mes)
CALL pFormalizarContrato(1, 1, DATE_SUB(CURDATE(), INTERVAL 60 DAY), DATE_ADD(CURDATE(), INTERVAL 180 DAY), 350.00);

-- Contrato 2 (ACTIVO): Carlos (Inquilino 2) en Habitación 2 (320€, fianza 640€ = 2 meses)
CALL pFormalizarContrato(2, 2, DATE_SUB(CURDATE(), INTERVAL 45 DAY), DATE_ADD(CURDATE(), INTERVAL 180 DAY), 640.00);

-- Contrato 3 (ACTIVO): Sophie (Inquilino 3) en Habitación 3 (500€, fianza 500€ = 1 mes)
CALL pFormalizarContrato(3, 3, DATE_SUB(CURDATE(), INTERVAL 30 DAY), DATE_ADD(CURDATE(), INTERVAL 200 DAY), 500.00);

-- Contrato 4 (RESERVADO - futuro): Elena (Inquilino 5) en Habitación 1 cuando termine el de Laura
CALL pFormalizarContrato(5, 1, DATE_ADD(CURDATE(), INTERVAL 185 DAY), DATE_ADD(CURDATE(), INTERVAL 365 DAY), 350.00);

-- Contrato 5 (VENCIDO EN FECHAS, PERO BLOQUEADO EN ACTIVO POR DEUDA - R.N.19): Javier (Inquilino 4) en Habitación 4
CALL pFormalizarContrato(4, 4, DATE_SUB(CURDATE(), INTERVAL 200 DAY), DATE_SUB(CURDATE(), INTERVAL 10 DAY), 400.00);


-- Gasto 1 (Vivienda 1, hace 15 días): 100.00 € entre 3 contratos activos (33.34 + 33.33 + 33.33 = 100.00 exactos)
INSERT INTO Gastos (viviendaId, fechaEmision, fechaVencimiento, importe) VALUES
(1, DATE_SUB(CURDATE(), INTERVAL 15 DAY), DATE_ADD(CURDATE(), INTERVAL 15 DAY), 100.00);

-- Gasto 2 (Vivienda 1, hace 40 días - ya vencido): 90.00 € entre 2 contratos activos en esa fecha (45.00 + 45.00)
INSERT INTO Gastos (viviendaId, fechaEmision, fechaVencimiento, importe) VALUES
(1, DATE_SUB(CURDATE(), INTERVAL 40 DAY), DATE_SUB(CURDATE(), INTERVAL 10 DAY), 90.00);

-- Gasto 3 (Vivienda 2, hace 50 días - ya vencido): 250.00 € asignado íntegramente al Contrato 5 de Javier
INSERT INTO Gastos (viviendaId, fechaEmision, fechaVencimiento, importe) VALUES
(2, DATE_SUB(CURDATE(), INTERVAL 50 DAY), DATE_SUB(CURDATE(), INTERVAL 20 DAY), 250.00);


-- Laura (Contrato 1) paga al completo sus liquidaciones del Gasto 1 y Gasto 2
CALL pRegistrarPagoLiquidacion(1, 33.34);
CALL pRegistrarPagoLiquidacion(4, 45.00);

-- Carlos (Contrato 2) hace un pago parcial de 20.00 € en su primera liquidación (debe el resto)
CALL pRegistrarPagoLiquidacion(2, 20.00);

-- Sophie (Contrato 3) y Javier (Contrato 5) no han pagado aún -> Quedan como morosos/pendientes


-- CASOS DE PRUEBA NEGATIVOS:
-- PRUEBA T1 (RN01 - Máximo 3 avales): Intentar añadir un 4º aval a Sophie (Inquilino 3) -> DEBE DAR ERROR
-- INSERT INTO Avales (inquilinoId, dni, nombre, telefono, ingresos) VALUES (3, '88888888K', 'Cuarto Aval', '600000000', 2000.00);

-- PRUEBA T1 (R.N.10 - Auto-aval): Intentar que Laura (11111111A) se avale a sí misma -> DEBE DAR ERROR
-- INSERT INTO Avales (inquilinoId, dni, nombre, telefono, ingresos) VALUES (1, '11111111A', 'Laura Gómez', '600111111', 2000.00);

-- PRUEBA T2 (R.N.02 - Solapamiento temporal): Intentar reservar Habitación 1 en fechas ocupadas por Laura -> DEBE DAR ERROR
-- INSERT INTO Contratos (habitacionId, fechaInicio, fechaFinal, fianza) VALUES (1, CURDATE(), DATE_ADD(CURDATE(), INTERVAL 30 DAY), 350.00);

-- PRUEBA T2 (R.N.13 - Límites de fianza): Intentar poner fianza de 100€ en Habitación 5 (precio 300€) -> DEBE DAR ERROR
-- INSERT INTO Contratos (habitacionId, fechaInicio, fechaFinal, fianza) VALUES (5, CURDATE(), DATE_ADD(CURDATE(), INTERVAL 60 DAY), 100.00);

-- PRUEBA T3 (R.N.03 - Aforo físico): Intentar añadir habitación de 2 plazas a Vivienda 1 (ya tiene 4/4 plazas) -> DEBE DAR ERROR
-- INSERT INTO Habitaciones (viviendaId, codigo, plazas, precio) VALUES (1, 'H4-EXTRA', 2, 400.00);

-- PRUEBA T5 (R.N.19 - Morosidad): Intentar que Javier (Inquilino 4, con deuda de 250€) firme nuevo contrato -> DEBE DAR ERROR
-- CALL pFormalizarContrato(4, 5, CURDATE(), DATE_ADD(CURDATE(), INTERVAL 90 DAY), 300.00);



-- F1: Ver la deuda pendiente del contrato con id = 1
-- SELECT fDeudaPendienteContrato(1) AS deuda_pendiente;

-- F2: Ver el estado derivado ('reservado', 'activo', 'finalizado') del contrato 1
-- SELECT fEstadoContrato(1) AS estado_contrato;

-- F3: Comprobar si la habitación 1 está libre entre el 1 de sept y el 30 de junio
-- Devuelve 1 (TRUE = disponible) o 0 (FALSE = ocupada)
-- SELECT fHabitacionDisponible(1, '2026-09-01', '2027-06-30') AS esta_disponible;

-- F4: Ver la solvencia total (ingresos + avales) del inquilino con id = 1
-- SELECT fSolvenciaTotalInquilino(1) AS solvencia_total;

-- F5: Ver el porcentaje de ocupación actual de la vivienda con id = 1
-- SELECT fPorcentajeOcupacionVivienda(1) AS porcentaje_ocupacion;