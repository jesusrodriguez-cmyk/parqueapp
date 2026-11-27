const express = require('express');
const mysql = require('mysql2/promise');
const bcrypt = require('bcryptjs');
const cors = require('cors');
const path = require('path');
require('dotenv').config();

const app = express();
app.use(cors());
app.use(express.json());
app.use(express.static(path.join(__dirname, 'public')));

const pool = mysql.createPool({
    host: process.env.DB_HOST || 'localhost',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'parqueapp_db',
    waitForConnections: true,
    connectionLimit: 10
});

// 1. REGISTRO DE USUARIOS
app.post('/api/registro', async (req, res) => {
    const { nombre, correo, telefono, password, rol, placa, tipo_vehiculo, marca_modelo, nombre_parqueadero, direccion_parqueadero } = req.body;
    const connection = await pool.getConnection();

    try {
        await connection.beginTransaction();
        const salt = await bcrypt.genSalt(10);
        const hash = await bcrypt.hash(password, salt);

        const [userResult] = await connection.query(
            'INSERT INTO usuarios (nombre, correo, telefono, contrasena_hash, rol) VALUES (?, ?, ?, ?, ?)',
            [nombre, correo, telefono, hash, rol || 'CLIENTE']
        );
        const idUsuario = userResult.insertId;

        if (rol === 'CLIENTE' && placa) {
            await connection.query(
                'INSERT INTO vehiculos (id_usuario, placa, tipo_vehiculo, marca_modelo) VALUES (?, ?, ?, ?)',
                [idUsuario, placa.toUpperCase(), tipo_vehiculo || 'AUTOMOVIL', marca_modelo || '']
            );
        } else if (rol === 'ADMIN_PARQUEADERO') {
            const [parqRes] = await connection.query(
                'INSERT INTO parqueaderos (id_admin, nombre, direccion, latitud, longitud) VALUES (?, ?, ?, ?, ?)',
                [idUsuario, nombre_parqueadero || `Parqueadero de ${nombre}`, direccion_parqueadero || 'Centro, Popayán', 2.4419, -76.6063]
            );
            const idParq = parqRes.insertId;
            await connection.query(
                'INSERT INTO cupos_disponibles (id_parqueadero, tipo_vehiculo, cupos_totales, cupos_disponibles) VALUES (?, "AUTOMOVIL", 20, 20), (?, "MOTOCICLETA", 30, 30)',
                [idParq, idParq]
            );
            await connection.query(
                'INSERT INTO tarifas (id_parqueadero, tipo_vehiculo, modalidad, valor_cop) VALUES (?, "AUTOMOVIL", "HORA", 3500), (?, "MOTOCICLETA", "HORA", 1800)',
                [idParq, idParq]
            );
        }

        await connection.commit();
        res.status(201).json({ mensaje: 'Usuario registrado con éxito', id_usuario: idUsuario });
    } catch (error) {
        await connection.rollback();
        if (error.code === 'ER_DUP_ENTRY') {
            return res.status(400).json({ error: 'El correo o la placa ya están registrados.' });
        }
        res.status(500).json({ error: 'Error al registrar usuario: ' + error.message });
    } finally {
        connection.release();
    }
});

// 2. INICIO DE SESIÓN
app.post('/api/login', async (req, res) => {
    const { correo, password, rol } = req.body;

    try {
        const [rows] = await pool.query('SELECT * FROM usuarios WHERE correo = ? AND rol = ?', [correo, rol]);
        if (rows.length === 0) {
            return res.status(401).json({ error: 'Credenciales incorrectas o rol no válido.' });
        }

        const usuario = rows[0];
        const passwordValida = await bcrypt.compare(password, usuario.contrasena_hash);
        if (!passwordValida) {
            return res.status(401).json({ error: 'Contraseña incorrecta.' });
        }

        let extraData = {};
        if (usuario.rol === 'CLIENTE') {
            const [vehiculos] = await pool.query('SELECT * FROM vehiculos WHERE id_usuario = ?', [usuario.id_usuario]);
            extraData.vehiculos = vehiculos;
        } else {
            const [parqueaderos] = await pool.query('SELECT * FROM parqueaderos WHERE id_admin = ?', [usuario.id_usuario]);
            extraData.parqueadero = parqueaderos[0] || null;
        }

        res.json({
            mensaje: 'Bienvenido a Parque App',
            usuario: {
                id_usuario: usuario.id_usuario,
                nombre: usuario.nombre,
                correo: usuario.correo,
                rol: usuario.rol,
                ...extraData
            }
        });
    } catch (error) {
        res.status(500).json({ error: 'Error en el servidor: ' + error.message });
    }
});

// 3. OBTENER PARQUEADEROS
app.get('/api/parqueaderos', async (req, res) => {
    try {
        const [parqueaderos] = await pool.query('SELECT * FROM parqueaderos');
        for (let p of parqueaderos) {
            const [cupos] = await pool.query('SELECT * FROM cupos_disponibles WHERE id_parqueadero = ?', [p.id_parqueadero]);
            const [tarifas] = await pool.query('SELECT * FROM tarifas WHERE id_parqueadero = ?', [p.id_parqueadero]);
            p.cupos = cupos;
            p.tarifas = tarifas;
        }
        res.json(parqueaderos);
    } catch (error) {
        res.status(500).json({ error: error.message });
    }
});

// Actualizar estado o cupos de parqueadero
app.put('/api/parqueaderos/:id/estado', async (req, res) => {
    const { estado_operativo } = req.body;
    try {
        await pool.query('UPDATE parqueaderos SET estado_operativo = ? WHERE id_parqueadero = ?', [estado_operativo, req.params.id]);
        res.json({ mensaje: 'Estado actualizado' });
    } catch (error) {
        res.status(500).json({ error: error.message });
    }
});

// 4. RESERVAS
app.post('/api/reservas', async (req, res) => {
    const { id_usuario, id_parqueadero, id_vehiculo, hora_proyectada_llegada } = req.body;
    const codigo_qr = 'PQ-' + Math.floor(1000 + Math.random() * 9000) + '-PO';

    try {
        const [result] = await pool.query(
            `INSERT INTO reservas (codigo_qr, id_usuario, id_parqueadero, id_vehiculo, hora_proyectada_llegada) 
             VALUES (?, ?, ?, ?, ?)`,
            [codigo_qr, id_usuario, id_parqueadero, id_vehiculo, hora_proyectada_llegada]
        );
        res.status(201).json({ mensaje: 'Reserva solicitada', id_reserva: result.insertId, codigo_qr });
    } catch (error) {
        res.status(500).json({ error: error.message });
    }
});

app.get('/api/reservas', async (req, res) => {
    try {
        const [rows] = await pool.query(`
            SELECT r.*, u.nombre AS cliente, v.placa, v.tipo_vehiculo, p.nombre AS parqueadero
            FROM reservas r
            JOIN usuarios u ON r.id_usuario = u.id_usuario
            JOIN vehiculos v ON r.id_vehiculo = v.id_vehiculo
            JOIN parqueaderos p ON r.id_parqueadero = p.id_parqueadero
            ORDER BY r.fecha_solicitud DESC
        `);
        res.json(rows);
    } catch (error) {
        res.status(500).json({ error: error.message });
    }
});

app.put('/api/reservas/:id', async (req, res) => {
    const { estado_reserva, motivo_rechazo } = req.body;
    try {
        await pool.query(
            'UPDATE reservas SET estado_reserva = ?, motivo_rechazo = ?, fecha_respuesta = NOW() WHERE id_reserva = ?',
            [estado_reserva, motivo_rechazo || null, req.params.id]
        );
        res.json({ mensaje: `Reserva actualizada a ${estado_reserva}` });
    } catch (error) {
        res.status(500).json({ error: error.message });
    }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
    console.log(`🚀 Parque App corriendo en http://localhost:${PORT}`);
});
