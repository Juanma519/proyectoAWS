-- SQL Script to initialize RDS database with employee payroll data
-- Database: appdb
-- Execute this script after RDS instance is created

-- Create empleados table
CREATE TABLE IF NOT EXISTS empleados (
    empleado_id SERIAL PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    apellido VARCHAR(100) NOT NULL,
    cuenta_bancaria VARCHAR(50) NOT NULL,
    salario_base DECIMAL(10, 2) NOT NULL,
    bonificacion DECIMAL(10, 2) DEFAULT 0.00,
    activo BOOLEAN DEFAULT TRUE,
    fecha_contratacion DATE DEFAULT CURRENT_DATE,
    departamento VARCHAR(100),
    puesto VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Create index for faster queries
CREATE INDEX idx_empleados_activo ON empleados(activo);
CREATE INDEX idx_empleados_departamento ON empleados(departamento);

-- Insert sample employee data
INSERT INTO empleados (nombre, apellido, cuenta_bancaria, salario_base, bonificacion, departamento, puesto, fecha_contratacion) VALUES
('Juan', 'Pérez', 'ACC-1001-5678', 3500.00, 500.00, 'Tecnología', 'Desarrollador Senior', '2020-01-15'),
('María', 'González', 'ACC-1002-5679', 4200.00, 600.00, 'Tecnología', 'Tech Lead', '2019-03-20'),
('Carlos', 'Rodríguez', 'ACC-1003-5680', 2800.00, 300.00, 'Ventas', 'Ejecutivo de Ventas', '2021-06-10'),
('Ana', 'Martínez', 'ACC-1004-5681', 5500.00, 800.00, 'Gerencia', 'Gerente de Producto', '2018-02-28'),
('Luis', 'Hernández', 'ACC-1005-5682', 3200.00, 400.00, 'Tecnología', 'Desarrollador', '2021-09-01'),
('Sofia', 'López', 'ACC-1006-5683', 3800.00, 500.00, 'Marketing', 'Marketing Manager', '2020-07-15'),
('Diego', 'García', 'ACC-1007-5684', 2500.00, 250.00, 'Soporte', 'Analista de Soporte', '2022-01-10'),
('Laura', 'Sánchez', 'ACC-1008-5685', 4500.00, 700.00, 'Tecnología', 'Arquitecto de Software', '2019-11-05'),
('Roberto', 'Torres', 'ACC-1009-5686', 3000.00, 350.00, 'Operaciones', 'Coordinador de Operaciones', '2020-12-01'),
('Patricia', 'Ramírez', 'ACC-1010-5687', 6000.00, 1000.00, 'Gerencia', 'Director de Tecnología', '2017-05-15'),
('Miguel', 'Flores', 'ACC-1011-5688', 2900.00, 300.00, 'Ventas', 'Ejecutivo de Ventas', '2021-08-20'),
('Carmen', 'Cruz', 'ACC-1012-5689', 3300.00, 450.00, 'Recursos Humanos', 'Especialista de RRHH', '2020-10-12'),
('Jorge', 'Morales', 'ACC-1013-5690', 4800.00, 650.00, 'Tecnología', 'DevOps Engineer', '2019-06-18'),
('Elena', 'Jiménez', 'ACC-1014-5691', 3600.00, 500.00, 'Marketing', 'Content Manager', '2021-03-25'),
('Fernando', 'Vargas', 'ACC-1015-5692', 2700.00, 280.00, 'Soporte', 'Soporte Técnico', '2022-02-14'),
('Daniela', 'Castillo', 'ACC-1016-5693', 5200.00, 750.00, 'Tecnología', 'Engineering Manager', '2018-09-30'),
('Ricardo', 'Mendoza', 'ACC-1017-5694', 3100.00, 400.00, 'Operaciones', 'Analista de Operaciones', '2021-04-08'),
('Valentina', 'Ortiz', 'ACC-1018-5695', 4000.00, 550.00, 'Producto', 'Product Owner', '2020-05-22'),
('Andrés', 'Ramos', 'ACC-1019-5696', 2600.00, 260.00, 'Ventas', 'Representante de Ventas', '2022-03-01'),
('Gabriela', 'Herrera', 'ACC-1020-5697', 7500.00, 1200.00, 'Gerencia', 'CEO', '2015-01-01');

-- Add some inactive employees for testing
INSERT INTO empleados (nombre, apellido, cuenta_bancaria, salario_base, bonificacion, activo, departamento, puesto, fecha_contratacion) VALUES
('Pedro', 'Silva', 'ACC-1021-5698', 3000.00, 300.00, FALSE, 'Tecnología', 'Desarrollador', '2019-01-01'),
('Isabel', 'Reyes', 'ACC-1022-5699', 2800.00, 250.00, FALSE, 'Soporte', 'Soporte Técnico', '2018-06-01');

-- Create payroll_history table for audit trail
CREATE TABLE IF NOT EXISTS payroll_history (
    id SERIAL PRIMARY KEY,
    empleado_id INTEGER REFERENCES empleados(empleado_id),
    mes_procesamiento VARCHAR(7) NOT NULL, -- YYYY-MM format
    salario_bruto DECIMAL(10, 2) NOT NULL,
    total_impuestos DECIMAL(10, 2) NOT NULL,
    salario_neto DECIMAL(10, 2) NOT NULL,
    estado_pago VARCHAR(50) NOT NULL,
    fecha_procesamiento TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    transaction_id VARCHAR(100),
    notas TEXT
);

-- Create index for payroll history
CREATE INDEX idx_payroll_history_empleado ON payroll_history(empleado_id);
CREATE INDEX idx_payroll_history_mes ON payroll_history(mes_procesamiento);
CREATE INDEX idx_payroll_history_estado ON payroll_history(estado_pago);

-- Function to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Trigger to automatically update updated_at
CREATE TRIGGER update_empleados_updated_at BEFORE UPDATE ON empleados
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- View for active employees with calculated data
CREATE OR REPLACE VIEW empleados_activos AS
SELECT 
    empleado_id,
    nombre,
    apellido,
    nombre || ' ' || apellido AS nombre_completo,
    cuenta_bancaria,
    salario_base,
    bonificacion,
    salario_base + bonificacion AS salario_bruto,
    departamento,
    puesto,
    fecha_contratacion,
    EXTRACT(YEAR FROM AGE(CURRENT_DATE, fecha_contratacion)) AS anos_servicio
FROM empleados
WHERE activo = TRUE
ORDER BY empleado_id;

-- View for payroll summary
CREATE OR REPLACE VIEW resumen_nomina AS
SELECT 
    departamento,
    COUNT(*) AS total_empleados,
    SUM(salario_base) AS total_salario_base,
    SUM(bonificacion) AS total_bonificaciones,
    SUM(salario_base + bonificacion) AS total_salario_bruto,
    AVG(salario_base + bonificacion) AS promedio_salario
FROM empleados
WHERE activo = TRUE
GROUP BY departamento
ORDER BY total_salario_bruto DESC;

-- Grant permissions (adjust user as needed)
-- GRANT SELECT, INSERT, UPDATE ON empleados TO payroll_lambda_user;
-- GRANT SELECT, INSERT ON payroll_history TO payroll_lambda_user;

-- Display summary
SELECT 'Database initialized successfully!' AS status;
SELECT COUNT(*) AS total_empleados_activos FROM empleados WHERE activo = TRUE;
SELECT COUNT(*) AS total_empleados_inactivos FROM empleados WHERE activo = FALSE;
SELECT * FROM resumen_nomina;
