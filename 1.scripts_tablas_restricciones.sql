-- ============================================================================
-- SCRIPT 1: CREACIÓN DE TABLAS Y RESTRICCIONES (DDL) - ROOMIEHUB
-- ============================================================================

-- 1. Borrado ordenado (de tablas hijas a tablas padre) para permitir re-ejecución
DROP TABLE IF EXISTS Liquidaciones;
DROP TABLE IF EXISTS Gastos;
DROP TABLE IF EXISTS InquilinosContratos;
DROP TABLE IF EXISTS Contratos;
DROP TABLE IF EXISTS Habitaciones;
DROP TABLE IF EXISTS Viviendas;
DROP TABLE IF EXISTS Avales;
DROP TABLE IF EXISTS Inquilinos;
DROP TABLE IF EXISTS Usuarios;

CREATE TABLE Usuarios (
    id INT PRIMARY KEY AUTO_INCREMENT,
    dni VARCHAR(15) NOT NULL,
    contrasena VARCHAR(255) NOT NULL,
    nombre VARCHAR(64) NOT NULL,
    apellido VARCHAR(64) NOT NULL,
    email VARCHAR(100) NOT NULL,
    telefono VARCHAR(20) NOT NULL,
    UNIQUE (dni),
    UNIQUE (email)
);

CREATE TABLE Viviendas (
    id INT PRIMARY KEY AUTO_INCREMENT,
    codigoFiscal VARCHAR(30) NOT NULL,
    direccion VARCHAR(150) NOT NULL,
    capacidadTotal INT NOT NULL,
    UNIQUE (codigoFiscal),
    CONSTRAINT chk_vivienda_capacidad CHECK (capacidadTotal >= 1)
);

CREATE TABLE Inquilinos (
    id INT PRIMARY KEY,
    documento VARCHAR(50) NOT NULL,
    genero ENUM('Masculino', 'Femenino', 'Otro') NOT NULL,
    estatus VARCHAR(50) NOT NULL,
    ingreso DECIMAL(10, 2) NOT NULL,
    FOREIGN KEY (id) REFERENCES Usuarios(id)
        ON UPDATE CASCADE
        ON DELETE CASCADE,
    CONSTRAINT chk_inquilino_ingreso CHECK (ingreso >= 0)
);

CREATE TABLE Avales (
    id INT PRIMARY KEY AUTO_INCREMENT,
    inquilinoId INT NOT NULL,
    dni VARCHAR(15) NOT NULL,
    nombre VARCHAR(100) NOT NULL,
    telefono VARCHAR(20) NOT NULL,
    ingresos DECIMAL(10, 2) NOT NULL,
    UNIQUE (dni, inquilinoId), 
    FOREIGN KEY (inquilinoId) REFERENCES Inquilinos(id)
        ON UPDATE CASCADE
        ON DELETE CASCADE,
    CONSTRAINT chk_aval_ingresos CHECK (ingresos > 0)
);

CREATE TABLE Habitaciones (
    id INT PRIMARY KEY AUTO_INCREMENT,
    viviendaId INT NOT NULL,
    codigo VARCHAR(20) NOT NULL,
    plazas INT NOT NULL,
    precio DECIMAL(8, 2) NOT NULL,
    UNIQUE (viviendaId, codigo), 
    FOREIGN KEY (viviendaId) REFERENCES Viviendas(id)
        ON UPDATE CASCADE
        ON DELETE CASCADE, 
    CONSTRAINT chk_habitacion_plazas CHECK (plazas >= 1),
    CONSTRAINT chk_habitacion_precio CHECK (precio > 0)
);

CREATE TABLE Gastos (
    id INT PRIMARY KEY AUTO_INCREMENT,
    viviendaId INT NOT NULL,
    fechaEmision DATE NOT NULL,
    fechaVencimiento DATE NOT NULL,
    importe DECIMAL(10, 2) NOT NULL,
    FOREIGN KEY (viviendaId) REFERENCES Viviendas(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_gasto_fechas CHECK (fechaVencimiento >= fechaEmision),
    CONSTRAINT chk_gasto_importe CHECK (importe > 0)
);

CREATE TABLE Contratos (
    id INT PRIMARY KEY AUTO_INCREMENT,
    habitacionId INT NOT NULL,
    fechaInicio DATE NOT NULL,
    fechaFinal DATE NOT NULL,
    fianza DECIMAL(8, 2) NOT NULL,
    FOREIGN KEY (habitacionId) REFERENCES Habitaciones(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_contrato_fechas CHECK (fechaFinal > fechaInicio),
    CONSTRAINT chk_contrato_fianza CHECK (fianza >= 0)
);

CREATE TABLE InquilinosContratos (
    id INT PRIMARY KEY AUTO_INCREMENT,
    inquilinoId INT NOT NULL,
    contratoId INT NOT NULL,
    UNIQUE (inquilinoId, contratoId),
    FOREIGN KEY (inquilinoId) REFERENCES Inquilinos(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    FOREIGN KEY (contratoId) REFERENCES Contratos(id)
        ON UPDATE CASCADE
        ON DELETE CASCADE
);

CREATE TABLE Liquidaciones (
    liquidacionId INT PRIMARY KEY AUTO_INCREMENT,
    contratoId INT NOT NULL,
    gastoId INT NOT NULL,
    consignado DECIMAL(10, 2) NOT NULL,
    importeRecaudado DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    UNIQUE (contratoId, gastoId), 
    FOREIGN KEY (contratoId) REFERENCES Contratos(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    FOREIGN KEY (gastoId) REFERENCES Gastos(id)
        ON UPDATE CASCADE
        ON DELETE CASCADE,
    CONSTRAINT chk_liquidacion_consignado CHECK (consignado > 0),
    CONSTRAINT chk_liquidacion_recaudado CHECK (importeRecaudado >= 0 AND importeRecaudado <= consignado)
);