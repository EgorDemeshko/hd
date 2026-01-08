-- Создаем схему для объектов участка предпродажной подготовки
CREATE SCHEMA IF NOT EXISTS prep_schema;
COMMENT ON SCHEMA prep_schema IS 'Схема для объектов базы данных участка предпродажной подготовки автосалона';

-- Устанавливаем поиск по схеме для удобства
SET search_path TO prep_schema, public;

-- Удаляем старые таблицы (для чистого развертывания). Порядок важен из-за внешних ключей.
DROP TABLE IF EXISTS prep_schema.quality_control CASCADE;
DROP TABLE IF EXISTS prep_schema.delivery_certificates CASCADE;
DROP TABLE IF EXISTS prep_schema.performed_services CASCADE;
DROP TABLE IF EXISTS prep_schema.warehouse_operations CASCADE;
DROP TABLE IF EXISTS prep_schema.work_orders CASCADE;
DROP TABLE IF EXISTS prep_schema.sales CASCADE;
DROP TABLE IF EXISTS prep_schema.service_types CASCADE;
DROP TABLE IF EXISTS prep_schema.service_categories CASCADE;
DROP TABLE IF EXISTS prep_schema.employees CASCADE;
DROP TABLE IF EXISTS prep_schema.cars CASCADE;
DROP TABLE IF EXISTS prep_schema.managers CASCADE;
DROP TABLE IF EXISTS prep_schema.clients CASCADE;

-- 1. Таблица "КЛИЕНТЫ"
-- Хранит информацию о всех клиентах автосалона
CREATE TABLE prep_schema.clients (
    client_id SERIAL PRIMARY KEY,
    client_code VARCHAR(20) UNIQUE NOT NULL,
    full_name VARCHAR(200) NOT NULL,
    phone VARCHAR(20) NOT NULL,
    email VARCHAR(100),
    passport_series VARCHAR(4),
    passport_number VARCHAR(6),
    registration_address TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    is_active BOOLEAN DEFAULT TRUE
);
COMMENT ON TABLE prep_schema.clients IS 'База клиентов автосалона';
COMMENT ON COLUMN prep_schema.clients.client_id IS 'Внутренний уникальный идентификатор клиента';
COMMENT ON COLUMN prep_schema.clients.client_code IS 'Уникальный код клиента (например, CL-00001)';
COMMENT ON COLUMN prep_schema.clients.full_name IS 'Полное имя клиента';
COMMENT ON COLUMN prep_schema.clients.phone IS 'Контактный телефон';
COMMENT ON COLUMN prep_schema.clients.passport_series IS 'Серия паспорта клиента';
COMMENT ON COLUMN prep_schema.clients.passport_number IS 'Номер паспорта клиента';
COMMENT ON COLUMN prep_schema.clients.registration_address IS 'Адрес регистрации клиента';

-- 2. Таблица "МЕНЕДЖЕРЫ"
-- Сотрудники отдела продаж
CREATE TABLE prep_schema.managers (
    manager_id SERIAL PRIMARY KEY,
    personal_number VARCHAR(20) UNIQUE NOT NULL,
    full_name VARCHAR(200) NOT NULL,
    phone VARCHAR(20),
    email VARCHAR(100),
    hire_date DATE NOT NULL,
    department VARCHAR(100) DEFAULT 'Отдел продаж',
    is_active BOOLEAN DEFAULT TRUE
);
COMMENT ON TABLE prep_schema.managers IS 'Сотрудники отдела продаж автосалона';
COMMENT ON COLUMN prep_schema.managers.personal_number IS 'Табельный номер менеджера';
COMMENT ON COLUMN prep_schema.managers.hire_date IS 'Дата приема на работу';

-- 3. Таблица "АВТОМОБИЛИ"
-- Автомобили, имеющиеся в автосалоне
CREATE TABLE prep_schema.cars (
    car_id SERIAL PRIMARY KEY,
    vin VARCHAR(17) UNIQUE NOT NULL,
    brand VARCHAR(50) NOT NULL,
    model VARCHAR(50) NOT NULL,
    trim_level VARCHAR(100),
    color VARCHAR(50),
    production_year INTEGER CHECK (production_year >= 2000 AND production_year <= EXTRACT(YEAR FROM CURRENT_DATE) + 1),
    engine_volume DECIMAL(3,1),
    transmission_type VARCHAR(30) CHECK (transmission_type IN ('Автоматическая', 'Механическая', 'Робот', 'Вариатор')),
    arrival_date DATE NOT NULL DEFAULT CURRENT_DATE,
    initial_mileage INTEGER DEFAULT 0,
    warehouse_location VARCHAR(50),
    status VARCHAR(30) DEFAULT 'На складе' CHECK (status IN ('На складе', 'Продан', 'В подготовке', 'Готов к выдаче', 'Выдан'))
);
COMMENT ON TABLE prep_schema.cars IS 'Автомобили на складе автосалона';
COMMENT ON COLUMN prep_schema.cars.vin IS 'Уникальный VIN-номер транспортного средства';
COMMENT ON COLUMN prep_schema.cars.engine_volume IS 'Объем двигателя в литрах';
COMMENT ON COLUMN prep_schema.cars.transmission_type IS 'Тип коробки передач';
COMMENT ON COLUMN prep_schema.cars.arrival_date IS 'Дата поступления автомобиля в автосалон';
COMMENT ON COLUMN prep_schema.cars.initial_mileage IS 'Пробег автомобиля при поступлении (км)';
COMMENT ON COLUMN prep_schema.cars.warehouse_location IS 'Место хранения на складе';
COMMENT ON COLUMN prep_schema.cars.status IS 'Текущий статус автомобиля';

-- 4. Таблица "ПРОДАЖИ"
-- Договоры купли-продажи
CREATE TABLE prep_schema.sales (
    sale_id SERIAL PRIMARY KEY,
    contract_number VARCHAR(50) UNIQUE NOT NULL,
    client_id INTEGER NOT NULL REFERENCES prep_schema.clients(client_id),
    manager_id INTEGER NOT NULL REFERENCES prep_schema.managers(manager_id),
    car_id INTEGER NOT NULL UNIQUE REFERENCES prep_schema.cars(car_id),
    sale_date DATE NOT NULL DEFAULT CURRENT_DATE,
    sale_price DECIMAL(12,2) NOT NULL CHECK (sale_price > 0),
    payment_method VARCHAR(50) CHECK (payment_method IN ('Наличные', 'Кредит', 'Рассрочка', 'Банковский перевод')),
    prepayment_amount DECIMAL(12,2) DEFAULT 0,
    prepayment_date DATE,
    sale_status VARCHAR(30) DEFAULT 'Оформлен' CHECK (sale_status IN ('Оформлен', 'Оплачен', 'Передан в подготовку', 'Аннулирован'))
);
COMMENT ON TABLE prep_schema.sales IS 'Договоры купли-продажи автомобилей';
COMMENT ON COLUMN prep_schema.sales.contract_number IS 'Уникальный номер договора';
COMMENT ON COLUMN prep_schema.sales.sale_price IS 'Окончательная цена продажи';
COMMENT ON COLUMN prep_schema.sales.payment_method IS 'Способ оплаты';
COMMENT ON COLUMN prep_schema.sales.prepayment_amount IS 'Сумма предоплаты';
COMMENT ON COLUMN prep_schema.sales.sale_status IS 'Статус договора продажи';

-- 5. Таблица "КАТЕГОРИИ УСЛУГ"
-- Группировка услуг по категориям
CREATE TABLE prep_schema.service_categories (
    category_id SERIAL PRIMARY KEY,
    category_code VARCHAR(20) UNIQUE NOT NULL,
    category_name VARCHAR(100) NOT NULL,
    description TEXT,
    sort_order INTEGER DEFAULT 0
);
COMMENT ON TABLE prep_schema.service_categories IS 'Категории услуг предпродажной подготовки';
COMMENT ON COLUMN prep_schema.service_categories.category_code IS 'Код категории (например, CLEANING, INSPECTION)';
COMMENT ON COLUMN prep_schema.service_categories.category_name IS 'Название категории';
COMMENT ON COLUMN prep_schema.service_categories.sort_order IS 'Порядок сортировки при отображении';

-- 6. Таблица "ТИПЫ УСЛУГ"
-- Конкретные виды работ
CREATE TABLE prep_schema.service_types (
    service_type_id SERIAL PRIMARY KEY,
    service_code VARCHAR(20) UNIQUE NOT NULL,
    service_name VARCHAR(200) NOT NULL,
    category_id INTEGER NOT NULL REFERENCES prep_schema.service_categories(category_id),
    description TEXT,
    standard_duration INTERVAL NOT NULL,
    complexity_level INTEGER CHECK (complexity_level BETWEEN 1 AND 5),
    is_mandatory BOOLEAN DEFAULT FALSE,
    base_cost DECIMAL(10,2) DEFAULT 0,
    requires_special_equipment BOOLEAN DEFAULT FALSE
);
COMMENT ON TABLE prep_schema.service_types IS 'Справочник конкретных услуг предпродажной подготовки';
COMMENT ON COLUMN prep_schema.service_types.service_code IS 'Код услуги (например, EXT_WASH, PAINT_CORRECTION)';
COMMENT ON COLUMN prep_schema.service_types.complexity_level IS 'Уровень сложности (1-5)';
COMMENT ON COLUMN prep_schema.service_types.base_cost IS 'Базовая стоимость выполнения услуги';
COMMENT ON COLUMN prep_schema.service_types.requires_special_equipment IS 'Требуется ли специальное оборудование';

-- 7. Таблица "СОТРУДНИКИ УЧАСТКА"
-- Персонал участка предпродажной подготовки
CREATE TABLE prep_schema.employees (
    employee_id SERIAL PRIMARY KEY,
    personal_number VARCHAR(20) UNIQUE NOT NULL,
    full_name VARCHAR(200) NOT NULL,
    position VARCHAR(100) NOT NULL,
    specialization VARCHAR(200),
    hire_date DATE NOT NULL,
    phone VARCHAR(20),
    email VARCHAR(100),
    qualification_level VARCHAR(50),
    is_active BOOLEAN DEFAULT TRUE,
    hourly_rate DECIMAL(10,2) DEFAULT 0,
    max_workload_hours_per_day INTEGER DEFAULT 8
);
COMMENT ON TABLE prep_schema.employees IS 'Сотрудники участка предпродажной подготовки';
COMMENT ON COLUMN prep_schema.employees.specialization IS 'Специализация (например, "Автослесарь", "Автомойщик", "Приемщик")';
COMMENT ON COLUMN prep_schema.employees.qualification_level IS 'Уровень квалификации (например, "3 разряд", "Старший мастер")';
COMMENT ON COLUMN prep_schema.employees.hourly_rate IS 'Часовая ставка оплаты труда';
COMMENT ON COLUMN prep_schema.employees.max_workload_hours_per_day IS 'Максимальная дневная нагрузка в часах';

-- 8. Таблица "СКЛАДСКИЕ ОПЕРАЦИИ"
-- Учет дополнительного оборудования и материалов
CREATE TABLE prep_schema.warehouse_operations (
    operation_id SERIAL PRIMARY KEY,
    car_id INTEGER NOT NULL REFERENCES prep_schema.cars(car_id),
    operation_type VARCHAR(50) NOT NULL CHECK (operation_type IN ('Выдача', 'Возврат', 'Установка')),
    item_name VARCHAR(200) NOT NULL,
    item_type VARCHAR(100) CHECK (item_type IN ('Коврики', 'Чехлы', 'Аксессуары', 'Запчасти', 'Расходники')),
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit VARCHAR(20) DEFAULT 'шт.',
    operation_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    responsible_employee_id INTEGER REFERENCES prep_schema.employees(employee_id),
    notes TEXT
);
COMMENT ON TABLE prep_schema.warehouse_operations IS 'Операции по выдаче дополнительного оборудования для автомобилей';
COMMENT ON COLUMN prep_schema.warehouse_operations.operation_type IS 'Тип операции: выдача, возврат или установка';
COMMENT ON COLUMN prep_schema.warehouse_operations.item_name IS 'Наименование выданного предмета';
COMMENT ON COLUMN prep_schema.warehouse_operations.item_type IS 'Категория выданного предмета';

-- 9. Таблица "РАБОЧИЕ ЗАДАНИЯ"
-- Задания на подготовку конкретных автомобилей
CREATE TABLE prep_schema.work_orders (
    work_order_id SERIAL PRIMARY KEY,
    order_number VARCHAR(50) UNIQUE NOT NULL,
    car_id INTEGER NOT NULL UNIQUE REFERENCES prep_schema.cars(car_id),
    sale_id INTEGER NOT NULL REFERENCES prep_schema.sales(sale_id),
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    planned_start_date DATE,
    planned_completion_date DATE NOT NULL,
    actual_start_date DATE,
    actual_completion_date DATE,
    priority_level INTEGER DEFAULT 3 CHECK (priority_level BETWEEN 1 AND 5),
    status VARCHAR(30) DEFAULT 'НАЗНАЧЕНО' CHECK (status IN ('НАЗНАЧЕНО', 'В РАБОТЕ', 'ПРИОСТАНОВЛЕНО', 'ЗАВЕРШЕНО', 'ОТМЕНЕНО')),
    total_estimated_hours DECIMAL(5,2),
    total_actual_hours DECIMAL(5,2),
    responsible_master_id INTEGER REFERENCES prep_schema.employees(employee_id),
    notes TEXT
);
COMMENT ON TABLE prep_schema.work_orders IS 'Рабочие задания на предпродажную подготовку';
COMMENT ON COLUMN prep_schema.work_orders.order_number IS 'Уникальный номер задания (например, WO-2024-001)';
COMMENT ON COLUMN prep_schema.work_orders.priority_level IS 'Уровень приоритета (1-высокий, 5-низкий)';
COMMENT ON COLUMN prep_schema.work_orders.total_estimated_hours IS 'Общая плановая трудоемкость в часах';
COMMENT ON COLUMN prep_schema.work_orders.total_actual_hours IS 'Фактическая трудоемкость в часах';
COMMENT ON COLUMN prep_schema.work_orders.responsible_master_id IS 'Ответственный мастер за все задание';

-- 10. Таблица "ВЫПОЛНЕННЫЕ РАБОТЫ"
-- Журнал выполнения конкретных услуг
CREATE TABLE prep_schema.performed_services (
    performed_service_id SERIAL PRIMARY KEY,
    work_order_id INTEGER NOT NULL REFERENCES prep_schema.work_orders(work_order_id),
    service_type_id INTEGER NOT NULL REFERENCES prep_schema.service_types(service_type_id),
    employee_id INTEGER NOT NULL REFERENCES prep_schema.employees(employee_id),
    sequence_number INTEGER NOT NULL,
    scheduled_date DATE NOT NULL,
    actual_start_time TIMESTAMP,
    actual_end_time TIMESTAMP,
    actual_duration INTERVAL GENERATED ALWAYS AS (
        CASE 
            WHEN actual_start_time IS NOT NULL AND actual_end_time IS NOT NULL 
            THEN actual_end_time - actual_start_time 
            ELSE NULL 
        END
    ) STORED,
    status VARCHAR(30) DEFAULT 'ЗАПЛАНИРОВАНО' CHECK (status IN ('ЗАПЛАНИРОВАНО', 'В РАБОТЕ', 'ВЫПОЛНЕНО', 'ОТМЕНЕНО', 'ПРОБЛЕМА')),
    quality_rating INTEGER CHECK (quality_rating BETWEEN 1 AND 5),
    materials_used TEXT,
    notes TEXT,
    CONSTRAINT unique_service_in_order UNIQUE (work_order_id, service_type_id),
    CONSTRAINT check_sequence_positive CHECK (sequence_number > 0)
);
COMMENT ON TABLE prep_schema.performed_services IS 'Факты выполнения услуг в рамках рабочих заданий';
COMMENT ON COLUMN prep_schema.performed_services.sequence_number IS 'Порядковый номер выполнения услуги в рамках задания';
COMMENT ON COLUMN prep_schema.performed_services.scheduled_date IS 'Плановая дата выполнения услуги';
COMMENT ON COLUMN prep_schema.performed_services.quality_rating IS 'Оценка качества выполнения (1-5)';
COMMENT ON COLUMN prep_schema.performed_services.materials_used IS 'Использованные материалы и их количество';

-- 11. Таблица "АКТЫ ГОТОВНОСТИ"
-- Документы о завершении подготовки
CREATE TABLE prep_schema.delivery_certificates (
    certificate_id SERIAL PRIMARY KEY,
    certificate_number VARCHAR(50) UNIQUE NOT NULL,
    work_order_id INTEGER NOT NULL UNIQUE REFERENCES prep_schema.work_orders(work_order_id),
    issued_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    master_employee_id INTEGER NOT NULL REFERENCES prep_schema.employees(employee_id),
    client_accepted BOOLEAN DEFAULT FALSE,
    client_signature_date TIMESTAMP,
    odometer_reading_at_delivery INTEGER NOT NULL CHECK (odometer_reading_at_delivery >= 0),
    fuel_level_percent INTEGER CHECK (fuel_level_percent BETWEEN 0 AND 100),
    exterior_condition_rating INTEGER CHECK (exterior_condition_rating BETWEEN 1 AND 5),
    interior_condition_rating INTEGER CHECK (interior_condition_rating BETWEEN 1 AND 5),
    client_comments TEXT,
    manager_comments TEXT
);
COMMENT ON TABLE prep_schema.delivery_certificates IS 'Акты о готовности автомобиля к выдаче клиенту';
COMMENT ON COLUMN prep_schema.delivery_certificates.certificate_number IS 'Уникальный номер акта (например, AC-2024-001)';
COMMENT ON COLUMN prep_schema.delivery_certificates.odometer_reading_at_delivery IS 'Показания одометра при передаче (км)';
COMMENT ON COLUMN prep_schema.delivery_certificates.fuel_level_percent IS 'Уровень топлива в баке (%)';
COMMENT ON COLUMN prep_schema.delivery_certificates.exterior_condition_rating IS 'Оценка состояния экстерьера (1-5)';
COMMENT ON COLUMN prep_schema.delivery_certificates.interior_condition_rating IS 'Оценка состояния интерьера (1-5)';

-- 12. Таблица "КОНТРОЛЬ КАЧЕСТВА"
-- Дополнительные проверки качества
CREATE TABLE prep_schema.quality_control (
    control_id SERIAL PRIMARY KEY,
    work_order_id INTEGER NOT NULL REFERENCES prep_schema.work_orders(work_order_id),
    control_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    controller_employee_id INTEGER NOT NULL REFERENCES prep_schema.employees(employee_id),
    control_type VARCHAR(50) CHECK (control_type IN ('ПРЕДВАРИТЕЛЬНЫЙ', 'ИТОГОВЫЙ', 'ВНЕПЛАНОВЫЙ')),
    exterior_check_passed BOOLEAN,
    interior_check_passed BOOLEAN,
    mechanical_check_passed BOOLEAN,
    electrical_check_passed BOOLEAN,
    overall_rating INTEGER CHECK (overall_rating BETWEEN 1 AND 5),
    defects_found TEXT,
    corrective_actions TEXT,
    recheck_required BOOLEAN DEFAULT FALSE,
    recheck_date DATE,
    notes TEXT
);
COMMENT ON TABLE prep_schema.quality_control IS 'Результаты контроля качества подготовки автомобилей';
COMMENT ON COLUMN prep_schema.quality_control.control_type IS 'Тип проверки качества';
COMMENT ON COLUMN prep_schema.quality_control.defects_found IS 'Обнаруженные дефекты';
COMMENT ON COLUMN prep_schema.quality_control.corrective_actions IS 'Предпринятые корректирующие действия';

-- ============================================
-- СОЗДАНИЕ ИНДЕКСОВ ДЛЯ ПРОИЗВОДИТЕЛЬНОСТИ
-- ============================================

-- Индексы по внешним ключам
CREATE INDEX idx_sales_client_id ON prep_schema.sales(client_id);
CREATE INDEX idx_sales_manager_id ON prep_schema.sales(manager_id);
CREATE INDEX idx_sales_car_id ON prep_schema.sales(car_id);
CREATE INDEX idx_service_types_category_id ON prep_schema.service_types(category_id);
CREATE INDEX idx_warehouse_operations_car_id ON prep_schema.warehouse_operations(car_id);
CREATE INDEX idx_work_orders_sale_id ON prep_schema.work_orders(sale_id);
CREATE INDEX idx_work_orders_status ON prep_schema.work_orders(status);
CREATE INDEX idx_work_orders_responsible_master ON prep_schema.work_orders(responsible_master_id);
CREATE INDEX idx_performed_services_work_order_id ON prep_schema.performed_services(work_order_id);
CREATE INDEX idx_performed_services_employee_id ON prep_schema.performed_services(employee_id);
CREATE INDEX idx_performed_services_scheduled_date ON prep_schema.performed_services(scheduled_date);
CREATE INDEX idx_delivery_certificates_work_order_id ON prep_schema.delivery_certificates(work_order_id);
CREATE INDEX idx_quality_control_work_order_id ON prep_schema.quality_control(work_order_id);

-- Индексы для часто используемых запросов
CREATE INDEX idx_cars_status ON prep_schema.cars(status);
CREATE INDEX idx_cars_brand_model ON prep_schema.cars(brand, model);
CREATE INDEX idx_sales_sale_date ON prep_schema.sales(sale_date);
CREATE INDEX idx_work_orders_dates ON prep_schema.work_orders(planned_completion_date, actual_completion_date);
CREATE INDEX idx_employees_position ON prep_schema.employees(position, is_active);

-- ============================================
-- ДОПОЛНИТЕЛЬНЫЕ ОГРАНИЧЕНИЯ (CONSTRAINTS)
-- ============================================

-- Проверка, что автомобиль в статусе "Продан" имеет запись в продажах
ALTER TABLE prep_schema.cars 
ADD CONSTRAINT car_sale_consistency 
CHECK (
    (status = 'Продан' AND EXISTS (
        SELECT 1 FROM prep_schema.sales s WHERE s.car_id = cars.car_id
    )) OR status != 'Продан'
);

-- Проверка, что дата завершения задания не раньше даты начала
ALTER TABLE prep_schema.work_orders 
ADD CONSTRAINT check_work_order_dates 
CHECK (
    (actual_start_date IS NULL AND actual_completion_date IS NULL) OR
    (actual_start_date IS NOT NULL AND actual_completion_date IS NOT NULL AND 
     actual_completion_date >= actual_start_date)
);

-- ============================================
-- ПРИМЕР ЗАПОЛНЕНИЯ СПРАВОЧНИКОВ
-- ============================================

-- Заполнение категорий услуг
INSERT INTO prep_schema.service_categories (category_code, category_name, description, sort_order) VALUES
('CLEANING', 'Мойка и уборка', 'Работы по очистке экстерьера и интерьера', 1),
('INSPECTION', 'Осмотр и диагностика', 'Проверка технического состояния', 2),
('CORRECTION', 'Коррекция дефектов', 'Устранение мелких повреждений', 3),
('PREPARATION', 'Финальная подготовка', 'Подготовка к выдаче клиенту', 4),
('ACCESSORIES', 'Установка аксессуаров', 'Монтаж дополнительного оборудования', 5);

-- Примеры сотрудников
INSERT INTO prep_schema.employees (personal_number, full_name, position, specialization, hire_date, qualification_level, hourly_rate) VALUES
('EMP-001', 'Иванов Сергей Петрович', 'Старший мастер', 'Автослесарь', '2023-01-15', '5 разряд', 500.00),
('EMP-002', 'Петрова Мария Ивановна', 'Приемщик', 'Администратор', '2023-03-20', 'Специалист', 350.00),
('EMP-003', 'Сидоров Алексей Владимирович', 'Автомойщик', 'Мойщик', '2023-06-10', '3 разряд', 300.00),
('EMP-004', 'Козлов Дмитрий Сергеевич', 'Мастер', 'Автоэлектрик', '2022-11-05', '4 разряд', 450.00);

-- Менеджеры отдела продаж
INSERT INTO prep_schema.managers (personal_number, full_name, phone, hire_date) VALUES
('MGR-001', 'Смирнова Анна Викторовна', '+79991112233', '2022-05-10'),
('MGR-002', 'Волков Павел Андреевич', '+79992223344', '2023-02-15'),
('MGR-003', 'Николаев Игорь Сергеевич', '+79993334455', '2021-11-20');