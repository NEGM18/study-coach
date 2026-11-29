# Topics Cleaning Pipeline 30-Chunk Spot-Check

Verifies 8-step cleaning + anonymization across active courses.

## Cleaning Audit Trail Summary

| Step | Rows Before | Rows After | Delta | Reason |
| --- | --- | --- | --- | --- |
| `remove_repeating_headers` | 1559 | 1559 | -0 | drop lines repeating >50% |
| `remove_metadata` | 1559 | 1559 | -0 | drop page numbers, URLs, emails, and copyright |
| `remove_ocr_garbage` | 1559 | 1559 | -0 | drop lines with <50% valid letters |
| `normalize_for_training` | 1559 | 1559 | -0 | apply shared Arabic/Latin normalization |
| `anonymize_names` | 1559 | 1559 | -0 | anonymize instructor names with P1, P2... |
| `filter_short_chunks` | 1559 | 1419 | -140 | drop chunks with <5 words |
| `deduplicate_chunks` | 1419 | 1413 | -6 | drop duplicates with >=90% similarity |
| `tag_language` | 1413 | 1413 | -0 | tag language as ar, en, or mixed |

## Spot-Check Sample (30 Chunks, Seed 42)

### Chunk 1: `c_software_l505_s94` (Course 5, Lec: `505`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
When to Use? • Work on devices of different sizes should use this pat-tern, • especially if they contain text-based content and forms.
```

- **Cleaned & Normalized Chunk**:

```text
when to use? • work on devices of different sizes should use this pat-tern, • especially if they contain text-based content and forms.
```

### Chunk 2: `c_os_l206_s39` (Course 2, Lec: `206`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
6.39 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Solution to Dining Philosophers (cont) void test (int i) { if ( (state[(i + 4) % 5] != EATING) && (state[i] == HUNGRY) && (state[(i + 1) % 5] != EATING) ) { state[i] = EATING ; self[i].signal () ; } } initialization_code() { for (int i = 0; i < 5; i++) state[i] = THINKING; } }
```

- **Cleaned & Normalized Chunk**:

```text
solution to dining philosophers (cont) void test (int i) { (state[i] == hungry) && state[i] = eating ; self[i].signal () ; initialization_code() { state[i] = thinking;
```

### Chunk 3: `c_os_l202_s13` (Course 2, Lec: `202`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
2.13 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Example of System Calls  System call sequence to copy the contents of one file to another file
```

- **Cleaned & Normalized Chunk**:

```text
example of system calls system call sequence to copy the contents of one file to another file
```

### Chunk 4: `c_embedded_systems_l403_s08` (Course 4, Lec: `403`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
8 CISC VS RISC Feature RISC CISC Instruction Set Smaller and simpler instruction set with a focus on basic operations. Instructions are typically uniform in length and complexity. Larger and more diverse instruction set with complex instructions capable of performing multiple operations in a single instruction. Instructions vary in length and complexity. Instruction Format Fixed-length instruction format, often with simple encoding. Variable-length instruction format, allowing for complex instructions with varying lengths. Instruction Execution Instructions typically execute in a single clock cycle (fast execution time). Some instructions may require multiple clock cycles to execute, depending on their complexity (Longer execution time). Pipeline Complexity Simple pipeline structure with few stages. Complex pipeline structure with multiple stages, including instruction decoding, execution, and completion. Memory Access Separate load/store instructions for accessing memory. Memory access instructions may be part of complex instructions, allowing operations to be performed directly on memory.
```

- **Cleaned & Normalized Chunk**:

```text
cisc vs risc feature risc cisc instruction set smaller and simpler instruction set with a focus on basic operations. instructions are typically uniform in length and complexity. larger and more diverse instruction set with complex instructions capable of performing multiple operations in a single instruction. instructions vary in length and complexity. instruction format fixed-length instruction format, often with simple encoding. variable-length instruction format, allowing for complex instructions with varying lengths. instruction execution instructions typically execute in a single clock cycle (fast execution time). some instructions may require multiple clock cycles to execute, depending on their complexity (longer execution time). pipeline complexity simple pipeline structure with few stages. complex pipeline structure with multiple stages, including instruction decoding, execution, and completion. memory access separate load/store instructions for accessing memory. memory access instructions may be part of complex instructions, allowing operations to be performed directly on memory.
```

### Chunk 5: `c_os_l212_s23` (Course 2, Lec: `212`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
12.23 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Disk Management  Low-level formatting, or physical formatting — Dividing a disk into sectors that the disk controller can read and write.  To use a disk to hold files, the operating system still needs to record its own data structures on the disk. z Partition the disk into one or more groups of cylinders. z Logical formatting or “making a file system”.  Boot block initializes system. z The bootstrap is stored in ROM. z Bootstrap loader program.  Methods such as sector sparing used to handle bad blocks.
```

- **Cleaned & Normalized Chunk**:

```text
disk management low-level formatting, or physical formatting — dividing a disk into sectors that the disk controller can read and write. to use a disk to hold files, the operating system still needs to record its own data structures on the disk. z partition the disk into one or more groups of cylinders. z logical formatting or “making a file system”. boot block initializes system. z the bootstrap is stored in rom. z bootstrap loader program. methods such as sector sparing used to handle bad blocks.
```

### Chunk 6: `c_os_l211_s25` (Course 2, Lec: `211`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
11.25 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Indexed Allocation – Mapping (Cont.)  Two-level index (maximum file size is 5123) LA / (512 x 512) Q1 R1 Q1 = displacement into outer-index R1 is used as follows: R1 / 512 Q2 R2 Q2 = displacement into block of index table R2 displacement into block of file:
```

- **Cleaned & Normalized Chunk**:

```text
indexed allocation – mapping (cont.) two-level index (maximum file size is 5123) q1 r1 q1 = displacement into outer-index r1 is used as follows: q2 r2 q2 = displacement into block of index table r2 displacement into block of file:
```

### Chunk 7: `c_os_l207_s30` (Course 2, Lec: `207`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
7.30 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Example of Banker’s Algorithm  5 processes P0 through P4; 3 resource types: A (10 instances), B (5instances), and C (7 instances) Snapshot at time T0: Allocation Max Available A B C A B C A B C P0 0 1 0 7 5 3 3 3 2 P1 2 0 0 3 2 2 P2 3 0 2 9 0 2 P3 2 1 1 2 2 2 P4 0 0 2 4 3 3
```

- **Cleaned & Normalized Chunk**:

```text
example of banker’s algorithm 5 processes p0 through p4; 3 resource types: a (10 instances), b (5instances), and c (7 instances) snapshot at time t0: allocation max available a b c a b c a b c p0 p1 p2 p3 p4
```

### Chunk 8: `c_os_l206_s19` (Course 2, Lec: `206`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
6.19 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Semaphore as General Synchronization Tool  Counting semaphore – integer value can range over an unrestricted domain  Binary semaphore – integer value can range only between 0 and 1; can be simpler to implement z Also known as mutex locks  Can implement a counting semaphore S as a binary semaphore  Provides mutual exclusion Semaphore mutex; // initialized to 1 do { wait (mutex); // Critical Section signal (mutex); // remainder section } while (TRUE);
```

- **Cleaned & Normalized Chunk**:

```text
semaphore as general synchronization tool counting semaphore – integer value can range over an unrestricted domain binary semaphore – integer value can range only between 0 and 1; can be simpler to implement z also known as mutex locks can implement a counting semaphore s as a binary semaphore provides mutual exclusion semaphore mutex; // initialized to 1 do { wait (mutex); // critical section signal (mutex); // remainder section } while (true);
```

### Chunk 9: `c_software_l509_s27` (Course 5, Lec: `509`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Example (continue)-code • The attacker abuses this script by manipulating the GET request with the following payload (input) : • The shell_exec function executes the following OS command: ping -n 3 8.8.8.8&dir. • The & symbol in Windows separates OS commands.
```

- **Cleaned & Normalized Chunk**:

```text
example (continue)-code • the attacker abuses this script by manipulating the get request with the following payload (input) : • the shell_exec function executes the following os command: ping -n 3 8.8.8.8&dir. • the & symbol in windows separates os commands.
```

### Chunk 10: `c_software_l503_s16` (Course 5, Lec: `503`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
5. Revenue Streams (R$) – Your revenue sources • Asset sale • Usage fee • Subscription fees • Lending / Renting / Leasing • Licensing • Brokerage fees • Advertising Canvas 5- Revenue Streams (R$)
```

- **Cleaned & Normalized Chunk**:

```text
5. revenue streams (r$) – your revenue sources asset sale usage fee subscription fees lending / renting / leasing licensing brokerage fees advertising canvas 5- revenue streams (r$)
```

### Chunk 11: `c_os_l205_s33` (Course 2, Lec: `205`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
5.33 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition NUMA and CPU Scheduling  (figure 5.9)
```

- **Cleaned & Normalized Chunk**:

```text
numa and cpu scheduling (figure 5.9)
```

### Chunk 12: `c_software_l504_s54` (Course 5, Lec: `504`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
STRUCTURAL Diagram 10 of 10 10. UML Deployment Diagram: Concept & Scope Bridging logical software architecture to physical cloud, VM, and hardware topology Definition & Physical Reality Core Node Types & Links The Deployment Diagram models the run-time architecture of physical and virtual ٠ Device Node (<>): Physical hardware machines (bare-metal rack servers, Cisco hardware systems. It maps logical software components and compiled binaries load balancers, edge loT sensors). (Artifacts) directly to processing nodes, containers, and network communication ٠ Execution Environment (<>): Software platform harnesses running inside nodes paths. (JVM, NodeJS, Kubernetes worker nodes, Docker daemons). Sparx Systems EU specifies: “With the deployment diagram, we build a bridge ٠ Communication Paths: Network connections labeled with protocols, ports, and between abstract components and their physical distribution. The artifact is used as encryption (TLS 1.3 / 443). the link: the physical manifestation of logical components." UML Reference Masterclass ٠ Sparx Systems EU Curriculum slide 54 of 50
```

- **Cleaned & Normalized Chunk**:

```text
structural diagram 10 of 10 10. uml deployment diagram: concept & scope bridging logical software architecture to physical cloud, vm, and hardware topology definition & physical reality core node types & links the deployment diagram models the run-time architecture of physical and virtual 0 device node (<>): physical hardware machines (bare-metal rack servers, cisco hardware systems. it maps logical software components and compiled binaries load balancers, edge lot sensors). (artifacts) directly to processing nodes, containers, and network communication 0 execution environment (<>): software platform harnesses running inside nodes paths. (jvm, nodejs, kubernetes worker nodes, docker daemons). sparx systems eu specifies: “with the deployment diagram, we build a bridge 0 communication paths: network connections labeled with protocols, ports, and between abstract components and their physical distribution. the artifact is used as encryption (tls 1.3 / 443). the link: the physical manifestation of logical components." uml reference masterclass 0 sparx systems eu curriculum slide 54 of 50
```

### Chunk 13: `c_software_l510_s85` (Course 5, Lec: `510`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Unit Testing - 85 Unit testing frameworks 3. JUnit: It is an open-source framework for testing Java-based applications and is compatible with almost all IDEs. It supports test-driven development, “first testing, then coding”. Key Features: ○ It implements test-driven development. ○ Allows easy integration with build tools like Gradle, Maven, and more. ○ Compatible with all popular IDEs. ○ Has a simple framework for writing automated tests and self-verifying tests. 4. TestNG: It is an NUnit and JUnit-inspired testing framework but comes with some new functionalities. It was designed to overcome JUnit’s limitations and is more reliable and robust. It covers all categories of testing—functional, end-to-end, etc. Key Features: ○ Easy to understand annotations and grouping of test cases. ○ Supports data-driven testing and generates detailed HTML reports. ○ Supported by various tools like Maven, Eclipse, and more. ○ Allows developers to set priorities for unit tests and run parallel tests. https://www.lambdatest.com/learning-hub/unit-testing ﻟﻼطﻼع ﻓﻘط
```

- **Cleaned & Normalized Chunk**:

```text
unit testing - 85 unit testing frameworks junit: it is an open-source framework for testing java-based applications and is compatible with almost all ides. it supports test-driven development, “first testing, then coding”. key features: it implements test-driven development. allows easy integration with build tools like gradle, maven, and more. compatible with all popular ides. has a simple framework for writing automated tests and self-verifying tests. testng: it is an nunit and junit-inspired testing framework but comes with some new functionalities. it was designed to overcome junit’s limitations and is more reliable and robust. it covers all categories of testing—functional, end-to-end, etc. key features: easy to understand annotations and grouping of test cases. supports data-driven testing and generates detailed html reports. supported by various tools like maven, eclipse, and more. allows developers to set priorities for unit tests and run parallel tests.
```

### Chunk 14: `c_os_l202_s29` (Course 2, Lec: `202`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
2.29 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Simple Structure  MS-DOS – written to provide the most functionality in the least space z Not divided into modules z Although MS-DOS has some structure, its interfaces and levels of functionality are not well separated
```

- **Cleaned & Normalized Chunk**:

```text
simple structure ms-dos – written to provide the most functionality in the least space z not divided into modules z although ms-dos has some structure, its interfaces and levels of functionality are not well separated
```

### Chunk 15: `c_os_l202_s25` (Course 2, Lec: `202`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
2.25 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition System Programs  Provide a convenient environment for program development and execution z Some of them are simply user interfaces to system calls; others are considerably more complex  File management - Create, delete, copy, rename, print, dump, list, and generally manipulate files and directories  Status information z Some ask the system for info - date, time, amount of available memory, disk space, number of users z Others provide detailed performance, logging, and debugging information z Typically, these programs format and print the output to the terminal or other output devices z Some systems implement a registry - used to store and retrieve configuration information
```

- **Cleaned & Normalized Chunk**:

```text
system programs provide a convenient environment for program development and execution z some of them are simply user interfaces to system calls; others are considerably more complex file management - create, delete, copy, rename, print, dump, list, and generally manipulate files and directories status information z some ask the system for info - date, time, amount of available memory, disk space, number of users z others provide detailed performance, logging, and debugging information z typically, these programs format and print the output to the terminal or other output devices z some systems implement a registry - used to store and retrieve configuration information
```

### Chunk 16: `c_os_l206_s01` (Course 2, Lec: `206`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition, Chapter 6: Process Synchronization
```

- **Cleaned & Normalized Chunk**:

```text
operating system concepts – 8th edition, chapter 6: process synchronization
```

### Chunk 17: `c_os_l211_s12` (Course 2, Lec: `211`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
11.12 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Allocation Methods  An allocation method refers to how disk blocks are allocated for files:  Contiguous allocation  Linked allocation  Indexed allocation
```

- **Cleaned & Normalized Chunk**:

```text
allocation methods an allocation method refers to how disk blocks are allocated for files: contiguous allocation linked allocation indexed allocation
```

### Chunk 18: `c_os_l211_s45` (Course 2, Lec: `211`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
11.45 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition NFS Mount Protocol  Establishes initial logical connection between server and client  Mount operation includes name of remote directory to be mounted and name of server machine storing it z Mount request is mapped to corresponding RPC and forwarded to mount server running on server machine z Export list – specifies local file systems that server exports for mounting, along with names of machines that are permitted to mount them  Following a mount request that conforms to its export list, the server returns a file handle—a key for further accesses  File handle – a file-system identifier, and an inode number to identify the mounted directory within the exported file system  The mount operation changes only the user’s view and does not affect the server side
```

- **Cleaned & Normalized Chunk**:

```text
nfs mount protocol establishes initial logical connection between server and client mount operation includes name of remote directory to be mounted and name of server machine storing it z mount request is mapped to corresponding rpc and forwarded to mount server running on server machine z export list – specifies local file systems that server exports for mounting, along with names of machines that are permitted to mount them following a mount request that conforms to its export list, the server returns a file handle—a key for further accesses file handle – a file-system identifier, and an inode number to identify the mounted directory within the exported file system the mount operation changes only the user’s view and does not affect the server side
```

### Chunk 19: `c_software_l512_s98` (Course 5, Lec: `512`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Putting it all together Order Product Invoice Salesman ccn salary User uid pass name oid placed _on iid paid _on qty pid price Customer Update invoice #1234 to paid
```

- **Cleaned & Normalized Chunk**:

```text
putting it all together order product invoice salesman ccn salary user uid pass name oid placed _on iid paid _on qty pid price customer update invoice #1234 to paid
```

### Chunk 20: `c_software_l505_s17` (Course 5, Lec: `505`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Modal Pane 1- Show only one page, with no other navigation options, until the user finishes the current task Description 1- the application reached a state which it shouldn’t or can’t proceed without input from the user When to Use? - Forces User to take action and can’t ignore it - When that’s done, he gets sent back to where he was before. Why to Use?
```

- **Cleaned & Normalized Chunk**:

```text
modal pane 1- show only one page, with no other navigation options, until the user finishes the current task description 1- the application reached a state which it shouldn’t or can’t proceed without input from the user when to use? - forces user to take action and can’t ignore it - when that’s done, he gets sent back to where he was before. why to use?
```

### Chunk 21: `c_os_l202_s16` (Course 2, Lec: `202`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
2.16 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition API – System Call – OS Relationship
```

- **Cleaned & Normalized Chunk**:

```text
api – system call – os relationship
```

### Chunk 22: `c_software_l503_s52` (Course 5, Lec: `503`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
5- Bait and Hoot 💧Bait and Hoot another form of free business model 💧 Customers start as Free user and then encourage to make purchases 💧Gillette sold razor handles at steep discount or even for free, to create demand on disposable blades
```

- **Cleaned & Normalized Chunk**:

```text
5- bait and hoot 💧bait and hoot another form of free business model customers start as free user and then encourage to make purchases 💧gillette sold razor handles at steep discount or even for free, to create demand on disposable blades
```

### Chunk 23: `c_os_l210_s08` (Course 2, Lec: `210`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
10.8 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Open Files  Several pieces of data are needed to manage open files: z File pointer: pointer to last read/write location, per process that has the file open z File-open count: counter of number of times a file is open – to allow removal of data from open-file table when last processes closes it z Disk location of the file: cache of data access information z Access rights: per-process access mode information
```

- **Cleaned & Normalized Chunk**:

```text
open files several pieces of data are needed to manage open files: z file pointer: pointer to last read/write location, per process that has the file open z file-open count: counter of number of times a file is open – to allow removal of data from open-file table when last processes closes it z disk location of the file: cache of data access information z access rights: per-process access mode information
```

### Chunk 24: `c_software_l508_s15` (Course 5, Lec: `508`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
The "Quality" Requirements While functional requirements explain what the system does, Non-Functional Requirements specify how well it performs. An app can have every requested button, but if it takes 30 seconds to load a page or crashes when 100 people visit at once, the software is useless. The Four Core Pillars • Speed & Responsiveness: How many milliseconds can an action take before the user feels delayed? • Reliability & Uptime: What percentage of the year must the service remain available without crashing? • Data Security: How is private personal and health information shielded from unauthorized access? • Scalability: Can the application handle sudden spikes in patient volume smoothly? Non-Functional Requirements
```

- **Cleaned & Normalized Chunk**:

```text
the "quality" requirements while functional requirements explain what the system does, non-functional requirements specify how well it performs. an app can have every requested button, but if it takes 30 seconds to load a page or crashes when 100 people visit at once, the software is useless. the four core pillars • speed & responsiveness: how many milliseconds can an action take before the user feels delayed? • reliability & uptime: what percentage of the year must the service remain available without crashing? • data security: how is private personal and health information shielded from unauthorized access? • scalability: can the application handle sudden spikes in patient volume smoothly? non-functional requirements
```

### Chunk 25: `c_software_l510_s79` (Course 5, Lec: `510`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Case Study: Online Courses Learning Website (Test Cases) Passed/Fail ed Actual Output Expected Result Scenario Description ID <<based on application run>> <<based on application run>> Course Found “Math- By [x]” • Register a Teacher X • “X” creates new course “Math” • search for course named “Math” 1 <<based on application run>> <<based on application run>> NOT FOUND • Register a Teacher X • “X” creates new course “Math” • search for course named “OS” 2 <<based on application run>> <<based on application run>> -Not Allowed Access - Redirect to “Payment Page” • Register a Teacher X •Register a student “Y” • “X” creates new course “Math” – Paid Course with 10$ cost. • student “Y” searched for course “Math” •Student “Y” tries to view course videos (without paying for it) 3
```

- **Cleaned & Normalized Chunk**:

```text
case study: online courses learning website (test cases) passed/fail ed actual output expected result scenario description id <<based on application run>> <<based on application run>> course found “math- by [x]” • register a teacher x • “x” creates new course “math” • search for course named “math” <<based on application run>> <<based on application run>> not found • register a teacher x • “x” creates new course “math” • search for course named “os” <<based on application run>> <<based on application run>> -not allowed access - redirect to “payment page” • register a teacher x •register a student “y” • “x” creates new course “math” – paid course with 10$ cost. • student “y” searched for course “math” •student “y” tries to view course videos (without paying for it)
```

### Chunk 26: `c_os_l211_s16` (Course 2, Lec: `211`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
11.16 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Extent-Based Systems  Many newer file systems (I.e. Veritas File System) use a modified contiguous allocation scheme  Extent-based file systems allocate disk blocks in extents  An extent is a contiguous block of disks z Extents are allocated for file allocation z A file consists of one or more extents.
```

- **Cleaned & Normalized Chunk**:

```text
extent-based systems many newer file systems (i.e. veritas file system) use a modified contiguous allocation scheme extent-based file systems allocate disk blocks in extents an extent is a contiguous block of disks z extents are allocated for file allocation z a file consists of one or more extents.
```

### Chunk 27: `c_software_l511_s26` (Course 5, Lec: `511`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Builder Example 1- Fast Food — p2 “FOUNDATION Customer Cashier Restaurant crew client director builder Order kid's meal Build Build Build Build (Set meal
```

- **Cleaned & Normalized Chunk**:

```text
builder example 1- fast food — p2 “foundation customer cashier restaurant crew client director builder order kid's meal build build build build (set meal
```

### Chunk 28: `c_software_l504_s51` (Course 5, Lec: `504`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Best Practices x] Confusing Components with Physical Nodes Labeling a component box as “Linux Server” or “AWS Cloud”. Hardware servers are Nodes in Deployment diagrams; components are logical software units. x] Ignoring Ports on Complex Boundaries Attaching 20 interface lollipops haphazardly across a component border rather than grouping related contracts onto designated boundary Ports. slide 51 of 50 ANTI-PATTERNS Component: Common Mistakes & Pitfalls Treating components as classes, direct coupling, and missing interface contracts ‎Direct Component-to-Component Coupling‏ زف ‎Connecting two component boxes with a raw solid association line without an interface. ‎Components must strictly interact through explicit Provided/Required interfaces! ‎Treating Small Classes as Components‏ زف ‎Creating a component for every small utility class (e.g., DateFormatterComponent).‏ ‎Components are coarse-grained, independently deployable units.‏ ‎UML Reference Masterclass ٠ Sparx Systems EU Curriculum
```

- **Cleaned & Normalized Chunk**:

```text
best practices x] confusing components with physical nodes labeling a component box as “linux server” or “aws cloud”. hardware servers are nodes in deployment diagrams; components are logical software units. x] ignoring ports on complex boundaries attaching 20 interface lollipops haphazardly across a component border rather than grouping related contracts onto designated boundary ports. slide 51 of 50 anti-patterns component: common mistakes & pitfalls treating components as classes, direct coupling, and missing interface contracts ‎direct component-to-component coupling‏ زف ‎connecting two component boxes with a raw solid association line without an interface. ‎components must strictly interact through explicit provided/required interfaces! ‎treating small classes as components‏ زف ‎creating a component for every small utility class (e.g., dateformattercomponent).‏ ‎components are coarse-grained, independently deployable units.‏ ‎uml reference masterclass 0 sparx systems eu curriculum
```

### Chunk 29: `c_embedded_systems_l403_s14` (Course 4, Lec: `403`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
14 Microprocessor vs Microcontroller 1. Integrated Components – Microprocessors:  They are standalone processing units that require external components such as memory, input/output peripherals, and additional support chips to function as a complete system. – Microcontrollers: • They integrate the CPU, memory (RAM and ROM/Flash), input/output ports, timers, and other peripherals into a single chip. • They are designed as self-contained systems, requiring minimal external components. 2. Functionality: – Microprocessors: • They are general-purpose computing devices used for a wide range of applications, from personal computers and servers to embedded systems. • They are highly flexible and capable of running various software applications. – Microcontrollers: • They are specialized for specific tasks and embedded applications. • They are typically used in embedded systems where real-time processing, low power consumption, and cost-effectiveness are critical factors.
```

- **Cleaned & Normalized Chunk**:

```text
microprocessor vs microcontroller 1. integrated components – microprocessors: they are standalone processing units that require external components such as memory, input/output peripherals, and additional support chips to function as a complete system. – microcontrollers: • they integrate the cpu, memory (ram and rom/flash), input/output ports, timers, and other peripherals into a single chip. • they are designed as self-contained systems, requiring minimal external components. 2. functionality: – microprocessors: they are general-purpose computing devices used for a wide range of applications, from personal computers and servers to embedded systems. they are highly flexible and capable of running various software applications. – microcontrollers: they are specialized for specific tasks and embedded applications. they are typically used in embedded systems where real-time processing, low power consumption, and cost-effectiveness are critical factors.
```

### Chunk 30: `c_os_l201_s15` (Course 2, Lec: `201`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
1.15 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition I/O Structure  After I/O starts, control returns to user program only upon I/O completion z Wait instruction idles the CPU until the next interrupt z Wait loop (contention for memory access) z At most one I/O request is outstanding at a time, no simultaneous I/O processing  After I/O starts, control returns to user program without waiting for I/O completion z System call – request to the operating system to allow user to wait for I/O completion z Device-status table contains entry for each I/O device indicating its type, address, and state z Operating system indexes into I/O device table to determine device status and to modify table entry to include interrupt
```

- **Cleaned & Normalized Chunk**:

```text
i/o structure after i/o starts, control returns to user program only upon i/o completion z wait instruction idles the cpu until the next interrupt z wait loop (contention for memory access) z at most one i/o request is outstanding at a time, no simultaneous i/o processing after i/o starts, control returns to user program without waiting for i/o completion z system call – request to the operating system to allow user to wait for i/o completion z device-status table contains entry for each i/o device indicating its type, address, and state z operating system indexes into i/o device table to determine device status and to modify table entry to include interrupt
```
