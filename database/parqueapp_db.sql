-- ============================================================
-- BASE DE DATOS COMPLETA: Parque App
-- Ubicación objetivo: Popayán, Colombia
-- Motor: InnoDB | Codificación: UTF-8 (utf8mb4_unicode_ci)
-- ============================================================

CREATE DATABASE IF NOT EXISTS parqueapp_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE parqueapp_db;

CREATE TABLE IF NOT EXISTS usuarios (
    id_usuario INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    correo VARCHAR(120) NOT NULL UNIQUE,
    telefono VARCHAR(15) NOT NULL,
    contrasena_hash VARCHAR(255) NOT NULL,
    rol ENUM('CLIENTE', 'ADMIN_PARQUEADERO') NOT NULL DEFAULT 'CLIENTE',
    fecha_registro DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS vehiculos (
    id_vehiculo INT AUTO_INCREMENT PRIMARY KEY,
    id_usuario INT NOT NULL,
    placa VARCHAR(10) NOT NULL UNIQUE,
    tipo_vehiculo ENUM('AUTOMOVIL', 'MOTOCICLETA', 'BICICLETA', 'VEHICULO_ELECTRICO') NOT NULL,
    marca_modelo VARCHAR(80),
    FOREIGN KEY (id_usuario) REFERENCES usuarios(id_usuario) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS parqueaderos (
    id_parqueadero INT AUTO_INCREMENT PRIMARY KEY,
    id_admin INT NOT NULL,
    nombre VARCHAR(120) NOT NULL,
    direccion VARCHAR(200) NOT NULL,
    sector VARCHAR(100) DEFAULT 'Popayán',
    latitud DECIMAL(10, 8) NOT NULL,
    longitud DECIMAL(11, 8) NOT NULL,
    estado_operativo ENUM('ABIERTO', 'CERRADO') DEFAULT 'ABIERTO',
    fecha_ultima_actualizacion_tarifa DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (id_admin) REFERENCES usuarios(id_usuario) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS cupos_disponibles (
    id_cupo INT AUTO_INCREMENT PRIMARY KEY,
    id_parqueadero INT NOT NULL,
    tipo_vehiculo ENUM('AUTOMOVIL', 'MOTOCICLETA', 'BICICLETA', 'VEHICULO_ELECTRICO') NOT NULL,
    cupos_totales INT NOT NULL DEFAULT 0,
    cupos_disponibles INT NOT NULL DEFAULT 0,
    FOREIGN KEY (id_parqueadero) REFERENCES parqueaderos(id_parqueadero) ON DELETE CASCADE,
    UNIQUE KEY uk_parqueadero_vehiculo (id_parqueadero, tipo_vehiculo)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS tarifas (
    id_tarifa INT AUTO_INCREMENT PRIMARY KEY,
    id_parqueadero INT NOT NULL,
    tipo_vehiculo ENUM('AUTOMOVIL', 'MOTOCICLETA', 'BICICLETA', 'VEHICULO_ELECTRICO') NOT NULL,
    modalidad ENUM('MINUTO', 'FRACCION_15MIN', 'HORA', 'TARIFA_PLENA') NOT NULL,
    valor_cop DECIMAL(10, 2) NOT NULL,
    FOREIGN KEY (id_parqueadero) REFERENCES parqueaderos(id_parqueadero) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS reservas (
    id_reserva INT AUTO_INCREMENT PRIMARY KEY,
    codigo_qr VARCHAR(50) NOT NULL UNIQUE,
    id_usuario INT NOT NULL,
    id_parqueadero INT NOT NULL,
    id_vehiculo INT NOT NULL,
    hora_proyectada_llegada DATETIME NOT NULL,
    estado_reserva ENUM('PENDIENTE', 'CONFIRMADA', 'RECHAZADA', 'COMPLETADA', 'CANCELADA', 'EXPIRADA') DEFAULT 'PENDIENTE',
    motivo_rechazo VARCHAR(200) NULL,
    fecha_solicitud DATETIME DEFAULT CURRENT_TIMESTAMP,
    fecha_respuesta DATETIME NULL,
    FOREIGN KEY (id_usuario) REFERENCES usuarios(id_usuario),
    FOREIGN KEY (id_parqueadero) REFERENCES parqueaderos(id_parqueadero),
    FOREIGN KEY (id_vehiculo) REFERENCES vehiculos(id_vehiculo)
) ENGINE=InnoDB;

DROP PROCEDURE IF EXISTS BuscarParqueaderosCercanos;
DELIMITER //
CREATE PROCEDURE BuscarParqueaderosCercanos(
    IN user_lat DECIMAL(10, 8),
    IN user_lng DECIMAL(11, 8),
    IN radio_km DECIMAL(5, 2)
)
BEGIN
    SELECT 
        p.id_parqueadero,
        p.nombre,
        p.direccion,
        p.latitud,
        p.longitud,
        p.estado_operativo,
        ( 6371 * ACOS(
            COS(RADIANS(user_lat)) * COS(RADIANS(p.latitud)) * 
            COS(RADIANS(p.longitud) - RADIANS(user_lng)) + 
            SIN(RADIANS(user_lat)) * SIN(RADIANS(p.latitud))
        )) AS distancia_km
    FROM parqueaderos p
    HAVING distancia_km <= radio_km
    ORDER BY distancia_km ASC;
END //
DELIMITER ;

-- Datos iniciales de prueba en Popayán
INSERT INTO usuarios (nombre, correo, telefono, contrasena_hash, rol) VALUES
('Juan Pérez', 'usuario@parqueapp.com', '3101234567', '$2b$10$e8T.Xv5cO7f2.ExampleHashUser', 'CLIENTE'),
('Carlos Rodríguez', 'admin@parqueapp.com', '3159876543', '$2b$10$e8T.Xv5cO7f2.ExampleHashAdmin', 'ADMIN_PARQUEADERO');

INSERT INTO vehiculos (id_usuario, placa, tipo_vehiculo, marca_modelo) VALUES
(1, 'HKL-482', 'AUTOMOVIL', 'Mazda 3 Red');

INSERT INTO parqueaderos (id_admin, nombre, direccion, sector, latitud, longitud, estado_operativo) VALUES
(2, 'Parqueadero Central Popayán', 'Calle 5 # 6-24, Centro Histórico', 'Popayán', 2.44190000, -76.60630000, 'ABIERTO');

INSERT INTO cupos_disponibles (id_parqueadero, tipo_vehiculo, cupos_totales, cupos_disponibles) VALUES
(1, 'AUTOMOVIL', 25, 12),
(1, 'MOTOCICLETA', 40, 18),
(1, 'BICICLETA', 15, 10),
(1, 'VEHICULO_ELECTRICO', 5, 2);

INSERT INTO tarifas (id_parqueadero, tipo_vehiculo, modalidad, valor_cop) VALUES
(1, 'AUTOMOVIL', 'HORA', 3500.00),
(1, 'AUTOMOVIL', 'MINUTO', 60.00),
(1, 'MOTOCICLETA', 'HORA', 1800.00),
(1, 'BICICLETA', 'HORA', 800.00),
(1, 'VEHICULO_ELECTRICO', 'HORA', 4000.00);

INSERT INTO reservas (codigo_qr, id_usuario, id_parqueadero, id_vehiculo, hora_proyectada_llegada, estado_reserva) VALUES
('PQ-8942-PO', 1, 1, 1, NOW() + INTERVAL 2 HOUR, 'CONFIRMADA');
