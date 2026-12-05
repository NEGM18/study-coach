# Topics Cleaning Pipeline 30-Chunk Spot-Check

Verifies 8-step cleaning + anonymization across active courses.

## Cleaning Audit Trail Summary

| Step | Rows Before | Rows After | Delta | Reason |
| --- | --- | --- | --- | --- |
| `remove_repeating_headers` | 2011 | 2011 | -0 | drop lines repeating >50% |
| `remove_metadata` | 2011 | 2011 | -0 | drop page numbers, URLs, emails, and copyright |
| `remove_ocr_garbage` | 2011 | 2011 | -0 | drop lines with <50% valid letters |
| `normalize_for_training` | 2011 | 2011 | -0 | apply shared Arabic/Latin normalization |
| `anonymize_names` | 2011 | 2011 | -0 | anonymize instructor names with P1, P2... |
| `filter_short_chunks` | 2011 | 1841 | -170 | drop chunks with <5 words |
| `deduplicate_chunks` | 1841 | 1832 | -9 | drop duplicates with >=90% similarity |
| `tag_language` | 1832 | 1832 | -0 | tag language as ar, en, or mixed |

## Spot-Check Sample (30 Chunks, Seed 42)

### Chunk 1: `c_software_l518_s13` (Course 5, Lec: `518`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
13 ©Ian Sommerville 2004 Software Engineering 7th edition Chapter 22 Slide The debugging process Locate error Design error repair Repair error Retest program Test results Specification Test cases
```

- **Cleaned & Normalized Chunk**:

```text
the debugging process locate error design error repair repair error retest program test results specification test cases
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

### Chunk 4: `c_software_l521_s28` (Course 5, Lec: `521`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Unstructured P2P • Unstructured P2P organizes the overlay network as a random graph. • Each node knows about a subset of nodes, its “neighbors”. • Neighbors are chosen in different ways: physically close nodes, nodes that joined at about the same time, etc. - • Data items are randomly mapped to some node in the system & lookup is random, unlike the structured lookup in Chord.
```

- **Cleaned & Normalized Chunk**:

```text
unstructured p2p • unstructured p2p organizes the overlay network as a random graph. • each node knows about a subset of nodes, its “neighbors”. • neighbors are chosen in different ways: physically close nodes, nodes that joined at about the same time, etc. - • data items are randomly mapped to some node in the system & lookup is random, unlike the structured lookup in chord.
```

### Chunk 5: `c_embedded_systems_l403_s08` (Course 4, Lec: `403`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
8 CISC VS RISC Feature RISC CISC Instruction Set Smaller and simpler instruction set with a focus on basic operations. Instructions are typically uniform in length and complexity. Larger and more diverse instruction set with complex instructions capable of performing multiple operations in a single instruction. Instructions vary in length and complexity. Instruction Format Fixed-length instruction format, often with simple encoding. Variable-length instruction format, allowing for complex instructions with varying lengths. Instruction Execution Instructions typically execute in a single clock cycle (fast execution time). Some instructions may require multiple clock cycles to execute, depending on their complexity (Longer execution time). Pipeline Complexity Simple pipeline structure with few stages. Complex pipeline structure with multiple stages, including instruction decoding, execution, and completion. Memory Access Separate load/store instructions for accessing memory. Memory access instructions may be part of complex instructions, allowing operations to be performed directly on memory.
```

- **Cleaned & Normalized Chunk**:

```text
cisc vs risc feature risc cisc instruction set smaller and simpler instruction set with a focus on basic operations. instructions are typically uniform in length and complexity. larger and more diverse instruction set with complex instructions capable of performing multiple operations in a single instruction. instructions vary in length and complexity. instruction format fixed-length instruction format, often with simple encoding. variable-length instruction format, allowing for complex instructions with varying lengths. instruction execution instructions typically execute in a single clock cycle (fast execution time). some instructions may require multiple clock cycles to execute, depending on their complexity (longer execution time). pipeline complexity simple pipeline structure with few stages. complex pipeline structure with multiple stages, including instruction decoding, execution, and completion. memory access separate load/store instructions for accessing memory. memory access instructions may be part of complex instructions, allowing operations to be performed directly on memory.
```

### Chunk 6: `c_os_l212_s23` (Course 2, Lec: `212`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
12.23 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Disk Management  Low-level formatting, or physical formatting — Dividing a disk into sectors that the disk controller can read and write.  To use a disk to hold files, the operating system still needs to record its own data structures on the disk. z Partition the disk into one or more groups of cylinders. z Logical formatting or “making a file system”.  Boot block initializes system. z The bootstrap is stored in ROM. z Bootstrap loader program.  Methods such as sector sparing used to handle bad blocks.
```

- **Cleaned & Normalized Chunk**:

```text
disk management low-level formatting, or physical formatting — dividing a disk into sectors that the disk controller can read and write. to use a disk to hold files, the operating system still needs to record its own data structures on the disk. z partition the disk into one or more groups of cylinders. z logical formatting or “making a file system”. boot block initializes system. z the bootstrap is stored in rom. z bootstrap loader program. methods such as sector sparing used to handle bad blocks.
```

### Chunk 7: `c_os_l211_s25` (Course 2, Lec: `211`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
11.25 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Indexed Allocation – Mapping (Cont.)  Two-level index (maximum file size is 5123) LA / (512 x 512) Q1 R1 Q1 = displacement into outer-index R1 is used as follows: R1 / 512 Q2 R2 Q2 = displacement into block of index table R2 displacement into block of file:
```

- **Cleaned & Normalized Chunk**:

```text
indexed allocation – mapping (cont.) two-level index (maximum file size is 5123) q1 r1 q1 = displacement into outer-index r1 is used as follows: q2 r2 q2 = displacement into block of index table r2 displacement into block of file:
```

### Chunk 8: `c_os_l207_s30` (Course 2, Lec: `207`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
7.30 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Example of Banker’s Algorithm  5 processes P0 through P4; 3 resource types: A (10 instances), B (5instances), and C (7 instances) Snapshot at time T0: Allocation Max Available A B C A B C A B C P0 0 1 0 7 5 3 3 3 2 P1 2 0 0 3 2 2 P2 3 0 2 9 0 2 P3 2 1 1 2 2 2 P4 0 0 2 4 3 3
```

- **Cleaned & Normalized Chunk**:

```text
example of banker’s algorithm 5 processes p0 through p4; 3 resource types: a (10 instances), b (5instances), and c (7 instances) snapshot at time t0: allocation max available a b c a b c a b c p0 p1 p2 p3 p4
```

### Chunk 9: `c_software_l521_s18` (Course 5, Lec: `521`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Multitiered Architectures (3 Tier Architecture) Figure 2-6. An example of a server acting as client.
```

- **Cleaned & Normalized Chunk**:

```text
multitiered architectures (3 tier architecture) figure 2-6. an example of a server acting as client.
```

### Chunk 10: `c_os_l206_s19` (Course 2, Lec: `206`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
6.19 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Semaphore as General Synchronization Tool  Counting semaphore – integer value can range over an unrestricted domain  Binary semaphore – integer value can range only between 0 and 1; can be simpler to implement z Also known as mutex locks  Can implement a counting semaphore S as a binary semaphore  Provides mutual exclusion Semaphore mutex; // initialized to 1 do { wait (mutex); // Critical Section signal (mutex); // remainder section } while (TRUE);
```

- **Cleaned & Normalized Chunk**:

```text
semaphore as general synchronization tool counting semaphore – integer value can range over an unrestricted domain binary semaphore – integer value can range only between 0 and 1; can be simpler to implement z also known as mutex locks can implement a counting semaphore s as a binary semaphore provides mutual exclusion semaphore mutex; // initialized to 1 do { wait (mutex); // critical section signal (mutex); // remainder section } while (true);
```

### Chunk 11: `c_software_l502_s08` (Course 5, Lec: `502`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
What is a functional requirement? A functional requirement describes a function/service that the software is to execute/provide. Sometimes known as capability or feature.
```

- **Cleaned & Normalized Chunk**:

```text
what is a functional requirement? a functional requirement describes a function/service that the software is to execute/provide. sometimes known as capability or feature.
```

### Chunk 12: `c_software_l521_s26` (Course 5, Lec: `521`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Characteristics of DHT • Scalable – to thousands, even millions of network nodes • Search time increases more slowly than size; usually Ο(log(N)) • Fault tolerant – able to re-organize itself when nodes fail
```

- **Cleaned & Normalized Chunk**:

```text
characteristics of dht • scalable – to thousands, even millions of network nodes • search time increases more slowly than size; usually Ο(log(n)) • fault tolerant – able to re-organize itself when nodes fail
```

### Chunk 13: `c_software_l509_s50` (Course 5, Lec: `509`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
12. Javascript == and === signs • In this example: 0 == ‘0’ • the == operator considers the string to be integer, because it will make the two values the same type prior to comparing. • This can lead to all sorts of problems that are difficult to track down. • https://www.dummies.com/web-design-developm ent/javascript/10-common-javascript-bugs-and-ho w-to-avoid-them/
```

- **Cleaned & Normalized Chunk**:

```text
12. javascript == and === signs • in this example: • the == operator considers the string to be integer, because it will make the two values the same type prior to comparing. • this can lead to all sorts of problems that are difficult to track down. ent/javascript/10-common-javascript-bugs-and-ho w-to-avoid-them/
```

### Chunk 14: `c_software_l514_s28` (Course 5, Lec: `514`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Sprint Review Meeting  Team presents what it accomplished during the sprint  Typically takes the form of a demo of new features or underlying architecture  Informal  2-hour prep time rule  Participants  Customers  Management  Product Owner  Other engineers
```

- **Cleaned & Normalized Chunk**:

```text
sprint review meeting team presents what it accomplished during the sprint typically takes the form of a demo of new features or underlying architecture informal 2-hour prep time rule participants customers management product owner other engineers
```

### Chunk 15: `c_os_l205_s33` (Course 2, Lec: `205`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
5.33 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition NUMA and CPU Scheduling  (figure 5.9)
```

- **Cleaned & Normalized Chunk**:

```text
numa and cpu scheduling (figure 5.9)
```

### Chunk 16: `c_software_l515_s85` (Course 5, Lec: `515`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Key points Requirements for a software system set out what the system should do and define constraints on its operation and implementation. Functional requirements are statements of the services that the system must provide or are descriptions of how some computations must be carried out. Non-functional requirements often constrain the system being developed and the development process being used. They often relate to the emergent properties of the system and therefore apply to the system as a whole. Chapter 4 Requirements Engineering 85 30/10/2014
```

- **Cleaned & Normalized Chunk**:

```text
key points requirements for a software system set out what the system should do and define constraints on its operation and implementation. functional requirements are statements of the services that the system must provide or are descriptions of how some computations must be carried out. non-functional requirements often constrain the system being developed and the development process being used. they often relate to the emergent properties of the system and therefore apply to the system as a whole.
```

### Chunk 17: `c_software_l510_s85` (Course 5, Lec: `510`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Unit Testing - 85 Unit testing frameworks 3. JUnit: It is an open-source framework for testing Java-based applications and is compatible with almost all IDEs. It supports test-driven development, “first testing, then coding”. Key Features: ○ It implements test-driven development. ○ Allows easy integration with build tools like Gradle, Maven, and more. ○ Compatible with all popular IDEs. ○ Has a simple framework for writing automated tests and self-verifying tests. 4. TestNG: It is an NUnit and JUnit-inspired testing framework but comes with some new functionalities. It was designed to overcome JUnit’s limitations and is more reliable and robust. It covers all categories of testing—functional, end-to-end, etc. Key Features: ○ Easy to understand annotations and grouping of test cases. ○ Supports data-driven testing and generates detailed HTML reports. ○ Supported by various tools like Maven, Eclipse, and more. ○ Allows developers to set priorities for unit tests and run parallel tests. https://www.lambdatest.com/learning-hub/unit-testing ﻟﻼطﻼع ﻓﻘط
```

- **Cleaned & Normalized Chunk**:

```text
unit testing - 85 unit testing frameworks junit: it is an open-source framework for testing java-based applications and is compatible with almost all ides. it supports test-driven development, “first testing, then coding”. key features: it implements test-driven development. allows easy integration with build tools like gradle, maven, and more. compatible with all popular ides. has a simple framework for writing automated tests and self-verifying tests. testng: it is an nunit and junit-inspired testing framework but comes with some new functionalities. it was designed to overcome junit’s limitations and is more reliable and robust. it covers all categories of testing—functional, end-to-end, etc. key features: easy to understand annotations and grouping of test cases. supports data-driven testing and generates detailed html reports. supported by various tools like maven, eclipse, and more. allows developers to set priorities for unit tests and run parallel tests.
```

### Chunk 18: `c_os_l202_s29` (Course 2, Lec: `202`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
2.29 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Simple Structure  MS-DOS – written to provide the most functionality in the least space z Not divided into modules z Although MS-DOS has some structure, its interfaces and levels of functionality are not well separated
```

- **Cleaned & Normalized Chunk**:

```text
simple structure ms-dos – written to provide the most functionality in the least space z not divided into modules z although ms-dos has some structure, its interfaces and levels of functionality are not well separated
```

### Chunk 19: `c_os_l202_s25` (Course 2, Lec: `202`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
2.25 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition System Programs  Provide a convenient environment for program development and execution z Some of them are simply user interfaces to system calls; others are considerably more complex  File management - Create, delete, copy, rename, print, dump, list, and generally manipulate files and directories  Status information z Some ask the system for info - date, time, amount of available memory, disk space, number of users z Others provide detailed performance, logging, and debugging information z Typically, these programs format and print the output to the terminal or other output devices z Some systems implement a registry - used to store and retrieve configuration information
```

- **Cleaned & Normalized Chunk**:

```text
system programs provide a convenient environment for program development and execution z some of them are simply user interfaces to system calls; others are considerably more complex file management - create, delete, copy, rename, print, dump, list, and generally manipulate files and directories status information z some ask the system for info - date, time, amount of available memory, disk space, number of users z others provide detailed performance, logging, and debugging information z typically, these programs format and print the output to the terminal or other output devices z some systems implement a registry - used to store and retrieve configuration information
```

### Chunk 20: `c_os_l206_s01` (Course 2, Lec: `206`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition, Chapter 6: Process Synchronization
```

- **Cleaned & Normalized Chunk**:

```text
operating system concepts – 8th edition, chapter 6: process synchronization
```

### Chunk 21: `c_os_l211_s12` (Course 2, Lec: `211`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
11.12 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Allocation Methods  An allocation method refers to how disk blocks are allocated for files:  Contiguous allocation  Linked allocation  Indexed allocation
```

- **Cleaned & Normalized Chunk**:

```text
allocation methods an allocation method refers to how disk blocks are allocated for files: contiguous allocation linked allocation indexed allocation
```

### Chunk 22: `c_os_l211_s45` (Course 2, Lec: `211`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
11.45 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition NFS Mount Protocol  Establishes initial logical connection between server and client  Mount operation includes name of remote directory to be mounted and name of server machine storing it z Mount request is mapped to corresponding RPC and forwarded to mount server running on server machine z Export list – specifies local file systems that server exports for mounting, along with names of machines that are permitted to mount them  Following a mount request that conforms to its export list, the server returns a file handle—a key for further accesses  File handle – a file-system identifier, and an inode number to identify the mounted directory within the exported file system  The mount operation changes only the user’s view and does not affect the server side
```

- **Cleaned & Normalized Chunk**:

```text
nfs mount protocol establishes initial logical connection between server and client mount operation includes name of remote directory to be mounted and name of server machine storing it z mount request is mapped to corresponding rpc and forwarded to mount server running on server machine z export list – specifies local file systems that server exports for mounting, along with names of machines that are permitted to mount them following a mount request that conforms to its export list, the server returns a file handle—a key for further accesses file handle – a file-system identifier, and an inode number to identify the mounted directory within the exported file system the mount operation changes only the user’s view and does not affect the server side
```

### Chunk 23: `c_software_l512_s98` (Course 5, Lec: `512`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Putting it all together Order Product Invoice Salesman ccn salary User uid pass name oid placed _on iid paid _on qty pid price Customer Update invoice #1234 to paid
```

- **Cleaned & Normalized Chunk**:

```text
putting it all together order product invoice salesman ccn salary user uid pass name oid placed _on iid paid _on qty pid price customer update invoice #1234 to paid
```

### Chunk 24: `c_software_l516_s22` (Course 5, Lec: `516`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Sequence diagram for Transfer Data Chapter 5 System Modeling 22 P: PatientInfo login ( ) D: Mentcare-DB AS: Authorization authorization [sendInfo] [sendSummary] Medical Receptionist PRS ok updateInfo( ) updatePRS (UID ) update (PID) update OK Message (OK) summarize (UID ) authorize (TF, UID) authorization authorize (TF, UID) :summary update (PID) UpdateSummary( ) logout () alt update OK Message (OK) 30/10/2014
```

- **Cleaned & Normalized Chunk**:

```text
sequence diagram for transfer data p: patientinfo login ( ) d: mentcare-db as: authorization authorization [sendinfo] [sendsummary] medical receptionist prs ok updateinfo( ) updateprs (uid ) update (pid) update ok message (ok) summarize (uid ) authorize (tf, uid) authorization authorize (tf, uid) :summary update (pid) updatesummary( ) logout () alt update ok message (ok)
```

### Chunk 25: `c_os_l202_s16` (Course 2, Lec: `202`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
2.16 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition API – System Call – OS Relationship
```

- **Cleaned & Normalized Chunk**:

```text
api – system call – os relationship
```

### Chunk 26: `c_software_l515_s18` (Course 5, Lec: `515`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
Requirements completeness and consistency In principle, requirements should be both complete and consistent. Complete They should include descriptions of all facilities required. Consistent There should be no conflicts or contradictions in the descriptions of the system facilities. In practice, because of system and environmental complexity, it is impossible to produce a complete and consistent requirements document. Chapter 4 Requirements Engineering 18 30/10/2014
```

- **Cleaned & Normalized Chunk**:

```text
requirements completeness and consistency in principle, requirements should be both complete and consistent. complete they should include descriptions of all facilities required. consistent there should be no conflicts or contradictions in the descriptions of the system facilities. in practice, because of system and environmental complexity, it is impossible to produce a complete and consistent requirements document.
```

### Chunk 27: `c_os_l210_s08` (Course 2, Lec: `210`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
10.8 Silberschatz, Galvin and Gagne ©2009 Operating System Concepts – 8th Edition Open Files  Several pieces of data are needed to manage open files: z File pointer: pointer to last read/write location, per process that has the file open z File-open count: counter of number of times a file is open – to allow removal of data from open-file table when last processes closes it z Disk location of the file: cache of data access information z Access rights: per-process access mode information
```

- **Cleaned & Normalized Chunk**:

```text
open files several pieces of data are needed to manage open files: z file pointer: pointer to last read/write location, per process that has the file open z file-open count: counter of number of times a file is open – to allow removal of data from open-file table when last processes closes it z disk location of the file: cache of data access information z access rights: per-process access mode information
```

### Chunk 28: `c_software_l520_s27` (Course 5, Lec: `520`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
27 ©Ian Sommerville 2004 Software Engineering 7th edition Chapter 11 Slide Sub-systems and modules l A sub-system is a system in its own right whose operation is independent of the services provided by other sub-systems. l A module is a system component that provides services to other components but would not normally be considered as a separate system.
```

- **Cleaned & Normalized Chunk**:

```text
sub-systems and modules a sub-system is a system in its own right whose operation is independent of the services provided by other sub-systems. a module is a system component that provides services to other components but would not normally be considered as a separate system.
```

### Chunk 29: `c_software_l518_s34` (Course 5, Lec: `518`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
34 ©Ian Sommerville 2004 Software Engineering 7th edition Chapter 22 Slide Arguments against formal methods l Require specialised notations that cannot be understood by domain experts. l Very expensive to develop a specification and even more expensive to show that a program meets that specification. l It may be possible to reach the same level of confidence in a program more cheaply using other V & V techniques.
```

- **Cleaned & Normalized Chunk**:

```text
arguments against formal methods require specialised notations that cannot be understood by domain experts. very expensive to develop a specification and even more expensive to show that a program meets that specification. it may be possible to reach the same level of confidence in a program more cheaply using other v & v techniques.
```

### Chunk 30: `c_software_l502_s59` (Course 5, Lec: `502`, Lang: `en`)

- **Original Slide Text (Anonymized)**:

```text
How to do a competitive analysis 5. Use a SWOT analysis Competitive intelligence will make up a significant part of your competitor analysis framework, but once you’ve gathered your information, you can turn the focus back to your company. A SWOT analysis helps you identify your company’s strengths and weaknesses. It also helps turn weaknesses into opportunities and assess threats you face based on your competition. During a SWOT analysis, ask yourself: ● What do we do well? ● What could we improve? ● Are there market gaps in our services? ● What new market trends are on the horizon? Tip: Your research from the previous steps in the competitive analysis will help you answer these questions and fill in your SWOT analysis. You can visually present your findings in a SWOT matrix, which is a four-box chart divided by category. https://asana.com/resources/competitive-analysis-example
```

- **Cleaned & Normalized Chunk**:

```text
how to do a competitive analysis 5. use a swot analysis competitive intelligence will make up a significant part of your competitor analysis framework, but once you’ve gathered your information, you can turn the focus back to your company. a swot analysis helps you identify your company’s strengths and weaknesses. it also helps turn weaknesses into opportunities and assess threats you face based on your competition. during a swot analysis, ask yourself: what do we do well? what could we improve? are there market gaps in our services? what new market trends are on the horizon? tip: your research from the previous steps in the competitive analysis will help you answer these questions and fill in your swot analysis. you can visually present your findings in a swot matrix, which is a four-box chart divided by category.
```
