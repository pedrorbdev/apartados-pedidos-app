import '../models/abono.dart';
import '../models/manualidad.dart';
import '../models/producto_manualidad.dart';

final mockManualidades = <Manualidad>[
  Manualidad(
    id: 'm001',
    cliente: 'Ana Torres',
    producto: 'Bolso tejido a crochet',
    fechaEntrega: DateTime(2026, 9, 25),
    estado: EstadoManualidad.pendiente,
    creadoPor: 'María López',
    createdAt: DateTime(2026, 9, 18),
    telefono: '+52 55 1234 5678',
    anticipo: 150,
    abonos: [Abono(fecha: DateTime(2026, 9, 20), monto: 100)],
    productos: [
      ProductoManualidad(nombre: 'Bolso tejido a crochet', costo: 300),
      ProductoManualidad(
        nombre: 'Forro de algodón',
        costo: 150,
        nota: 'Forro a juego, color beige',
      ),
    ],
  ),
  Manualidad(
    id: 'm002',
    cliente: 'Carlos Mendoza',
    producto: 'Maceta de cerámica personalizada',
    fechaEntrega: DateTime(2026, 9, 15),
    estado: EstadoManualidad.retrasado,
    creadoPor: 'Jorge Ruiz',
    createdAt: DateTime(2026, 9, 1),
    telefono: '+52 55 2345 6789',
    anticipo: 320,
    productos: [
      ProductoManualidad(
        nombre: 'Maceta de cerámica personalizada',
        costo: 320,
        nota: 'Esmalte mate con el nombre grabado',
      ),
    ],
  ),
  Manualidad(
    id: 'm003',
    cliente: 'Lucía Fernández',
    producto: 'Álbum de fotos decorado',
    fechaEntrega: DateTime(2026, 9, 30),
    estado: EstadoManualidad.completado,
    creadoPor: 'María López',
    createdAt: DateTime(2026, 9, 10),
    telefono: '+52 55 3456 7890',
    abonos: [Abono(fecha: DateTime(2026, 9, 22), monto: 280)],
    productos: [
      ProductoManualidad(nombre: 'Álbum de fotos decorado', costo: 280),
    ],
  ),
  Manualidad(
    id: 'm004',
    cliente: 'Pedro Gutiérrez',
    producto: 'Llavero bordado a mano',
    fechaEntrega: DateTime(2026, 9, 20),
    estado: EstadoManualidad.entregado,
    creadoPor: 'Sofía Herrera',
    createdAt: DateTime(2026, 9, 5),
    telefono: '+52 55 4567 8901',
    anticipo: 120,
    productos: [
      ProductoManualidad(nombre: 'Llavero bordado a mano', costo: 120),
    ],
  ),
  Manualidad(
    id: 'm005',
    cliente: 'Elena Castro',
    producto: 'Cojín tejido con iniciales',
    fechaEntrega: DateTime(2026, 10, 5),
    estado: EstadoManualidad.pendiente,
    creadoPor: 'Jorge Ruiz',
    createdAt: DateTime(2026, 9, 12),
    telefono: '+52 55 5678 9012',
    pagado: true,
    productos: [
      ProductoManualidad(nombre: 'Cojín tejido con iniciales', costo: 240),
      ProductoManualidad(
        nombre: 'Funda de lino',
        costo: 150,
        nota: 'Funda lavable, se entrega aparte',
      ),
    ],
  ),
  Manualidad(
    id: 'm006',
    cliente: 'Ricardo Salas',
    producto: 'Lámpara de madera tallada',
    fechaEntrega: DateTime(2026, 9, 8),
    estado: EstadoManualidad.cancelado,
    creadoPor: 'Sofía Herrera',
    createdAt: DateTime(2026, 8, 28),
    telefono: '+52 55 6789 0123',
    anticipo: 200,
    abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 150)],
    productos: [
      ProductoManualidad(
        nombre: 'Lámpara de madera tallada',
        costo: 600,
        nota: 'Incluye foco cálido',
      ),
    ],
  ),
  Manualidad(
    id: 'm007',
    cliente: 'Rosa Delgado',
    producto: 'Arcoíris de macramé',
    fechaEntrega: DateTime(2026, 10, 10),
    estado: EstadoManualidad.pendiente,
    creadoPor: 'María López',
    createdAt: DateTime(2026, 9, 20),
    telefono: '+52 55 7890 1234',
    productos: [
      ProductoManualidad(
        nombre: 'Arcoíris de macramé',
        nota: 'El precio se define cuando se mide la pared',
      ),
      ProductoManualidad(nombre: 'Llavero de hilos'),
    ],
  ),
];
