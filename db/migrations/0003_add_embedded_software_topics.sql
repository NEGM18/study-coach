-- 0003_add_embedded_software_topics.sql — add embedded_systems (4) and software (5) courses & topics.
-- Generated from db/seed/course_topics_seed.json (preserves existing courses 1 ds and 3 ai).

begin;

insert into public.courses (course_id, code, name, name_ar, description) values
    (4, 'embedded_systems', 'Embedded Systems & Microcontrollers', 'الأنظمة المدمجة والمتحكمات الدقيقة', 'Embedded system architectures, RISC vs CISC, AVR ATmega32 memory and GPIO, and serial protocols (USART, SPI).'),
    (5, 'software', 'Software Engineering', 'هندسة البرمجيات', 'SDLC process models, Agile/Scrum, requirements engineering, business models, project management, UML, UI design, testing, design patterns, and architecture.')
on conflict (course_id) do update set code = excluded.code, name = excluded.name,
    name_ar = excluded.name_ar, description = excluded.description;

insert into public.course_topics (topic_id, course_id, name, description) values
    (401, 4, 'Embedded Systems Fundamentals and Classification', 'Definitions of embedded systems, IoT applications, design constraints (power, size, cost, real-time), and embedded system classifications.'),
    (402, 4, 'Programmable Embedded HW/SW Architecture', 'Unified HW/SW architecture, toolchain (compiler, assembler, linker, bootloader), sensors, actuators, ADC/DAC, PCB, and basic circuit elements.'),
    (403, 4, 'Processor Instruction Sets and Memory Models', 'Fetch-decode-execute cycle, RISC vs CISC architectures, Von Neumann vs Harvard memory models, microprocessor vs microcontroller comparison, x86/ARM.'),
    (404, 4, 'AVR Microcontroller Architecture and Families', '8-bit AVR RISC architecture, tinyAVR/megaAVR/XMEGA families, internal blocks, status register (SREG), and power-saving sleep modes.'),
    (405, 4, 'ATmega32 Memory Organization', 'ATmega32 Harvard memory spaces: Flash program memory, SRAM data memory map (GPRs, I/O registers, extended I/O), and non-volatile EEPROM.'),
    (406, 4, 'ATmega32 Pinout, GPIO Ports, and Digital I/O', 'Microcontroller pins (VCC, GND, RESET, XTAL, PWM, ADC), GPIO ports A/B/C/D, DDRx/PORTx/PINx registers, and AVR C LED control examples.'),
    (407, 4, 'Serial Communication Fundamentals', 'Serial vs parallel transmission, synchronous vs asynchronous protocols, baud rate, frame structure, duplex modes, and bus protocol factors.'),
    (408, 4, 'USART and UART Communication in AVR', 'AVR USART/UART framing (start, stop, parity bits), UDR0 data register, UCSR0A/B/C status and control registers, UBRR baud rate, and TX/RX C code.'),
    (409, 4, 'SPI Hardware Configuration and Data Transfer', 'Serial Peripheral Interface master-slave topology (MOSI, MISO, SCK, SS/CS), CPOL/CPHA modes, shift registers, multi-slave select, and daisy chaining.'),
    (410, 4, 'ATmega32 SPI Registers and Programming', 'AVR SPI control/status/data registers (SPCR, SPSR, SPDR), SPIF polling, clock prescalers (SPR0/1), master/slave C code, and SPI tradeoffs.'),
    (411, 4, 'other', 'Non-content slides: lecture titles, outlines, agenda slides, thank-you transition slides, and course administration.'),
    (501, 5, 'Software Process Models (SDLC)', 'Software engineering definitions, SDLC phases, Code-and-Fix, classical Waterfall model, risk-driven Spiral model, and process tradeoffs.'),
    (502, 5, 'Agile Methodology and Scrum', 'Agile Manifesto values and 12 principles, Extreme Programming (XP) practices, Scrum roles (Product Owner, Scrum Master, Dev Team), sprints, and backlogs.'),
    (503, 5, 'Requirements Engineering and SRS', 'Functional vs non-functional requirements, IEEE SRS quality attributes (verifiable, consistent, traceable), elicitation, user stories, MoSCoW, SWOT, and competitive analysis.'),
    (504, 5, 'Business Models and Startup Financing', 'Business Model Canvas 9 building blocks, market segmentation, revenue streams, breakeven, unbundling/long-tail/multi-sided patterns, angel investors, crowdfunding, VC, and incubators.'),
    (505, 5, 'Software Project Management and Scheduling', 'Project estimation (KLOC, cost), Work Breakdown Structure (WBS), responsibility matrices, Gantt charts, PERT networks, resource histograms, risk plans, and Critical Path Method (CPM).'),
    (506, 5, 'Unified Modeling Language (UML)', 'UML 2.5 behavioral and structural modeling notation: Use Case (actors, extend/include), Activity (fork/join, swimlanes), State Machine (transitions, guards), Sequence (lifelines, messages), Interaction Overview, Class (inheritance, aggregation, composition), Object, Package, Component, and Deployment diagrams.'),
    (507, 5, 'UI Design and Interaction Patterns', 'User interface navigation models (hub-and-spoke, pyramid, breadcrumbs, fat menus), page layout hierarchy (accordion, titled sections, grid), forms, tables, and list patterns.'),
    (508, 5, 'Software Documentation and Specifications', 'Technical software documentation artifacts: executive summary, product requirements document (PRD), scope boundaries and change control, functional and non-functional specification tables, high-level and low-level system design documents, database schema docs, REST API contracts, deployment pipeline plans, and plain-language engineering writing.'),
    (509, 5, 'Software Quality Assurance and Common Bugs', 'Software quality assurance (SQA), Capability Maturity Model (CMM levels 1-5), process maturity, software metrics (LOC, KLOC, function points, defect removal efficiency DRE), and common coding defects: buffer overflow, SQL injection, OS command injection, integer overflow, array out-of-bounds, unbounded resource allocation, infinite loops, infinite recursion, null pointer dereference, and uninitialized variables.'),
    (510, 5, 'Software Testing and Test Automation', 'Static vs dynamic software verification, test visibility levels (black-box, gray-box, white-box), unit/integration/system/smoke/acceptance testing, top-down stubs and bottom-up drivers, equivalence partitioning, boundary value analysis, statement/decision/branch/condition coverage, flow graphs, test case templates, TDD (Red-Green-Refactor), AAA pattern, xUnit, and NUnit.'),
    (511, 5, 'Object-Oriented Design Patterns (GoF)', 'Gang of Four design patterns (problem, intent, UML, consequences) focusing on Creational patterns: Singleton, Factory Method, Abstract Factory, Builder, and Prototype.'),
    (512, 5, 'Software Architecture Patterns and ORM', 'Software architecture patterns (Layered, Shared-Data repository, MVC, MVP, MVVM with two-way data binding, Client-Server, Peer-to-Peer), Dependency Injection (DI), DRY principle, Object-Relational Mapping (ORM impedance mismatch, single/class/concrete table inheritance), Entity Framework (DbContext, Code First, DbSet, fluent API), and Java Persistence API (JPA @Entity, @OneToMany, @ManyToMany).'),
    (513, 5, 'other', 'Non-content slides: title covers, copyright/webinar notices, standalone agendas, reference lists, and Q&A thank-you slides.')
on conflict (topic_id) do update set course_id = excluded.course_id, name = excluded.name,
    description = excluded.description;

commit;
