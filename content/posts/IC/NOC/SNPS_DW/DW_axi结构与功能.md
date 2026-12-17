---
title: "DW_axi结构与功能"
date: 2026-12-14T00:10:39+08:00
draft: false
categories: ["NOC"]
tags: ["SOC", "BUS", "AXI4"]
description: "本篇文章描述DesignWare DW_axi IP的结构与功能，包含整体架构、decoder、arbiter、事务管理等，并结合代码对关键模块进行解析"

---

# DW_axi结构与功能

本篇文章描述DesignWare DW_axi IP的结构与功能，包含整体架构、decoder、arbiter、事务管理等，并结合代码对关键模块进行解析

## 1. DW_axi架构

### 1.1 总体架构

DW_axi是典型的Crossbar类型总线，主端口、从端口均可配置为1对多，M个主端口、S个从端口极限情况为全互联M*N条数据通路。如图所示为2\*2全互联结构示意图：DW_axi主端口的核心单元包括AW/AR Decoder、事务管理、mstnum/ID拼接、B/R Arbiter、W数据demux；从端口包含AW/AR/W Arbiter、B/R mstnum/ID恢复。此外DW_axi还包含多片防死锁、QoS、死锁事务监测等模块，并且可选共享层设计，图中并未展示。

![2x2全互联Crossbar架构](/images/DW_axi结构与功能/image-28.png)

### 1.2 关键单元

#### 1.2.1 Decoder

DW_axi从机对各个主机的可见性（Visibility）可以理解为静态编译的路由表，如下图示例的可见性矩阵。这是Decoder的重要依据：只有可见的Slave才会被Decoder路由到对应Master的请求。DW_axi为基于地址的Decoder，实现方式为：根据当前Master所有可见的Slave的addr region对事务进行地址判断，如果命中当前Master的某一个可见Slave的addr region，则将事务请求路由至该Slave；如果未命中任何Slave，则将事务路由至Default Slave：S0，S0会在B/R通道响应DECERR，并且根据AR指令返回对应拍数的rdata。

**Master-Slave可见性矩阵：**

| Slave          | M1 | M2 | M3 | M4 | M5 | M6 | M7 | M8 | 备注 |
|----------------|----|----|----|----|----|----|----|----|------|
| S1(PCIe)       |    |    | ✓  | ✓  |    |    |    |    | 高性能外设，仅部分Master可见 |
| S2(32b桥)      | ✓  | ✓  | ✓  | ✓  | ✓  |    |    |    | 32bit桥接 |
| S3(AHB桥)      | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  |    | AHB桥接 |
| S4(SRAM0)      | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | 内部SRAM |
| S5(SRAM1)      | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | 内部SRAM |
| S6(stream0)    | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | Stream接口 |
| S7(stream1)    | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | ✓  | Stream接口 |
| **S0(default)**| **全部可见** | | | | | | | | 默认Slave，未命中地址时路由至此 |

#### 1.2.2 主端口事务管理idmask

事务管理是Crossbar最核心的功能，idmask的设计也可也作为用户inhouse AXI接口的设计参考。
idmask核心信号如下：分别记录活跃的id、每个id对应的slave port num以及每个id的计数值。

![cpl_slot_num_oh 信号](/images/DW_axi结构与功能/image-1.png)
**cpl_slot_num_oh**：当前槽位对应的事务完成一次
![slot_id_match_oh](/images/DW_axi结构与功能/image-2.png)
**slot_id_match_oh**：当前槽位和当前事务匹配且存在在途事务
![freeslot_oh](/images/DW_axi结构与功能/image-4.png)
**freeslot_oh**：当前事务没有和任何槽位匹配，按照优先级从低到高选择1个无在途事务的槽位
![slot_inactive_oh](/images/DW_axi结构与功能/image-6.png)
**slot_inactive_oh**：当前槽位在途事务计数值为0
![issued_slot_num_oh](/images/DW_axi结构与功能/image-5.png)
**issued_slot_num_oh**：槽位匹配或槽位不匹配但分配新槽位
![act_count_r 更新](/images/DW_axi结构与功能/image-12.png)
![act_count_r 策略](/images/DW_axi结构与功能/image-7.png)
**act_count_r**更新策略：槽位匹配/分配新槽位，计数器要加1，槽位完成计数器减1，同时发生则保持
![masked_tx_acc_by_pl_r](/images/DW_axi结构与功能/image-8.png)
**masked_tx_acc_by_pl_r**：当被mask的valid与下游握手时（并未真正握手）锁存状态，当不再mask时退出状态
![wait_for_tx_acc_by_pl_r](/images/DW_axi结构与功能/image-23.png)
**wait_for_tx_acc_by_pl_r**：当valid且下游反压时进入等待传输状态，当下游解除反压时退出等待传输状态，等待状态会将关闭mask，保持valid为高
![mask_valid_o 逻辑](/images/DW_axi结构与功能/image-24.png)
**mask_valid_o**：valid屏蔽条件，纯组合逻辑，和valid_i同拍
- 当前事务id与槽位匹配，但是却映射到了另一个slave
- 或当前事务对应槽位计数器达到最大
- 或当前事务没有和任何槽位匹配且无法分配槽位
- 或共享层mask
- 且不是等待传输的状态

![act_ids_buffer](/images/DW_axi结构与功能/image-9.png)

**act_ids_buffer**：AW通道已经发送事务id缓冲区，无论是否相同id，均独占一个槽位；缓存id为了提供给W通道查询slave port
- 位宽AXI_ID_W*(MAX_UID*MAX_CA_ID+pipeline stages)，pipeline_stages是通道+Arbiter打拍级数总和（pipeline缓存事务命令的能力）

**act_ids_pointer_buffer**：id缓冲器指针
- act_ids_buffer需要容纳MAX_UID*MAX_CA_ID+pipeline stages个id，因此指针位宽需要clogb2(MAX_UID*MAX_CA_ID+pipeline stages-1)，这里IP给的位宽直接就是MAX_UID*MAX_CA_ID+pipeline stages-1，根据代码里指针回环的逻辑，高位并没有用到

![act_ids_pointer_buffer](/images/DW_axi结构与功能/image-13.png)
![act_ids_pointer_buffer](/images/DW_axi结构与功能/image-14.png)

#### 1.2.2 主端口W通道数据路由
W通道通过将事务与AW通道进行匹配来获取id/slave num，并且将id添加至payload中，然后向从端口发起传输请求。AW将issuedtx_slot_oh_mux、act_ids、act_sums、act_ids_buffer输入给W通道，W处理流程为：
**valid_lp**：对不和任何槽位匹配的事务进行mask
![valid_lp](/images/DW_axi结构与功能/image-27.png)
**id_dummy**：从act_ids_buffer读取当前事务id
![id_dummy](/images/DW_axi结构与功能/image-15.png)
**issuedtx_slot_oh_mux**：AW给过来的id槽位onehot，目的是**提前**让W通道计数器加1
![issuedtx_slot_oh_mux](/images/DW_axi结构与功能/image-19.png)
**id_slot_match_oh**：根据id和计数器产生槽位onehot
![id_slot_match_oh](/images/DW_axi结构与功能/image-16.png)
**masked_tx_acc_by_pl_r**：当被mask的valid/last与下游握手时（并未真正握手）锁存状态，当不再mask时退出状态
![masked_tx_acc_by_pl_r](/images/DW_axi结构与功能/image-22.png)
**wait_for_tx_acc_r**：当valid且下游反压且时进入等待传输状态，当下游解除反压时退出等待传输状态，等待状态会将关闭mask，保持valid为高
![wait_for_tx_acc_r](/images/DW_axi结构与功能/image-25.png)
**mask_valid_o**：valid屏蔽条件
- 当前事务没有与任何id槽位进行匹配（产生了Early Write Data）
- 且不是等待传输的状态
![mask_valid_o](/images/DW_axi结构与功能/image-26.png)

**wd_cpl_acc**：当前事务写数据完成
**wd_cpl_acc_slot_oh**：完成事务id槽位onhot
![wd_cpl_acc_slot_oh](/images/DW_axi结构与功能/image-21.png)

**act_wcounts**：W通道本地计数器记录进行相应槽位的id的在途事务
- 每当AW通道发出去一条指令，计数器加1
- last/valid/ready握手标识完成一个事务的传输，计数器减1
- 为什么不直接用AW通道的计数器：由于AW通道**对同ID但不同从机**事务进行mask，直至当前事务完成才会发起下一个事务，因此AW通道并不会产生错误路由。AW计数器只有B返回时才进行减1，而如果上一个事务W通道传输完成了，但是B通道并未响应，此时计数器并不为0，当下一个同ID的事务wdata到来，且目的地是另一个从机。W根据计数器认为**当前id槽位**有新的匹配事务产生id_slot_match_oh，导致将新事物路错误由到老的从机。
- 解决办法有2个：1是本地维护计数器，只要W通道last拉起就标志W通道完成一个事务，计数器就需要减1。（如果计数器不为0，因为计数器加1是由issuedtx_slot_oh_mux触发，说明累计了多个**同id同从机**的事务，因此继续保持原来的从机路由不会出错；如果计数器为0，则新事务wdata不会和任何槽位匹配而被阻塞）；第2个办法是参考AW的处理方法，对于每个新事务不光匹配id，还需要判断slave port是否匹配，否则进行mask，而W通道事务本身不包含slave port信息，实现上还需要先与AW事务匹配来获取id和slave port，实现起来比较麻烦。

![act_wcounts](/images/DW_axi结构与功能/image-17.png)

#### 1.2.3 B/R通道响应路由
事务从主端口路由至从端口时，会将master port添加至事务id，待从端口事务返回时，从id中剥离到master port，然后向对应的主端口进行路由。

#### 1.2.4 从端口事务管理
主端口和从端口事务管理最大的区别在于：
- 主端口需要考虑事务解码后往哪个从端口路由，对于同id事务需要避免往不同从端口路由，因此需要区分同id和不同id，并且要进行地址和响应通道的事务关联；
- 从端口则不要考虑这些，因为从端口路由至不同主端口的事务之间没有关联，id也各不相同。
从DesignWare的配置界面我们也可也窥探其设计逻辑：主端口可以配置Unique/Per_Uinque，分别表示不同id和每个id下的outstanding能力；从端口只需要配置Forwarding。
![DW_axi config interface](/images/DW_axi结构与功能/image-29.png)
![DW_axi config interface](/images/DW_axi结构与功能/image-30.png)

**tx_count**：仲裁选中某个主机与从机握手时，计数器加1；响应通道完成事务时，计数器减1
![tx_count](/images/DW_axi结构与功能/image-33.png)
![tx_count](/images/DW_axi结构与功能/image-31.png)
![tx_count](/images/DW_axi结构与功能/image-32.png)

#### 1.2.5 从端口写数据保序WRORDER
AXI4要求wdata必须按照awaddr的顺序传输，因此从端口的W通道不能像其他通道那样进行仲裁，这可能导致数据和地址顺序不一致。取而代之W通道通过wrorder buffer来实现保顺：slave AW接收各个master的传输时，将master port按照AW的授权顺序缓存进wrorder buffer，W从buffer中顺序pop master进行授权。

AXI4不支持写交织，但是wrorder确是按照交织的需求进行设计的，下面对关键设计进行介绍，以学习其思想。

**firstpnd_mst_mux**：满足以下条件时bypass fifo output，直接使用AW给过来的mstnum，减少1个死周期；否则使用fifo输出
- fifo为空
- 写交织深度=1或者开启Arbiter pipeline
- 没有共享写数据通道或AW共享层开启pipeline
- 没有开启多周期仲裁
- AW2W没有pipeline

![WRORDER firstpnd mux](/images/DW_axi结构与功能/image-49.png)

**slot_firstpnd_act_oh/mstnum_active**：当前firstpnd_mst_mux已经存在活跃slot
![slot_firstpnd_act_oh](/images/DW_axi结构与功能/image-53.png)

**fifo push_n**：AW通道接收一笔mp的传输时isseed_tx，**不触发bypass条件**时将mstnum推入W的first pending fifo；fifo深度为从端口所支持的outsanding的大小
![fifo push](/images/DW_axi结构与功能/image-44.png)
![fifo structure](/images/DW_axi结构与功能/image-43.png)
![fifo push timing](/images/DW_axi结构与功能/image-47.png)

**fifo pop_n**：fifo pop时到下一个first_mst
- fifo非空
- fifo当前输出的first_mst被仲裁
- burst第一拍数据被外部slave接收
- 当前firstpnd_mst_mux不存在活跃slot（避免对相同mst进行交织传输）

![fifo pop timing](/images/DW_axi结构与功能/image-45.png)

**can_send_vld_frm_aw**：满足以下条件时bypass fifo push，直接根据vld向Arbiter发起仲裁请求，减少1个死周期
- AW完成一笔传输
- 完成AW传输的mstnum对应主机W通道valid拉高
- firstpending mstbnum master W通道没有活跃事务
- 对于当前mstbnum存在可用槽位
- fifo为空
- 交织深度>1时，不存在对某个主机的传输发起了仲裁请求（如果已经有主机发起仲裁请求，可能还没有被授权，不能再次发起请求）
- 写交织深度=1或者开启Arbiter pipeline
- 没有共享写数据通道或AW共享层开启pipeline
- AW2W没有pipeline
- 没有开启多周期仲裁

![can_send_vld_frm_aw](/images/DW_axi结构与功能/image-48.png)

**free_slot_oh**：当前slot不活跃且firstpnd_mst_mux也没有活跃slot（不会对同一个mstnum进行交织）
![free_slot_oh](/images/DW_axi结构与功能/image-55.png)

**slot_newtx_oh**：判断出现了一个新的交织事务slot并分配槽位
- free_slot_oh给出可分配槽位
- 非bypass时fifo pop时刻；bypass fifo push时，直接发起仲裁请求时刻且(非事务完成阶段或开启Arbiter pipeline)
- 非完成阶段

![slot_newtx_oh](/images/DW_axi结构与功能/image-54.png)

**slot_cpltx_oh**：cpltx时刻产生对应mstnum的槽位完成标志
- 仲裁器授权的mstnum对应的槽位
- 对应槽位是活跃状态
- 完成时刻

![slot_cpltx_oh](/images/DW_axi结构与功能/image-58.png)

**bus_slot_mst**：记录每个slot的mstnum
![bus_slot_mst](/images/DW_axi结构与功能/image-57.png)

**bus_slot_act**：记录每个slot是否活跃
- slot_newtx_oh将对应槽位置1
- slot_cpltx_oh将对应槽位置0

![bus_slot_act](/images/DW_axi结构与功能/image-51.png)

**mst_req_mux_din**：构建mux输入数据结构，维度WID*2，第0维度由WID个firstpnd_mst_mux组成，第1维度由bus_slot_mst组成。free_slot_oh[WID-1:0]的每bit进行选择，1选择firstpnd_mst_mux，0选择bus_slot_mst
![mst_req_mux_din](/images/DW_axi结构与功能/image-60.png)

**req_o**：向Arbiter发起仲裁请求
- slot活跃的会继续发起请求
- 新分配槽位的事务且（fifo非空或者bypass fifo，否则freeslot_oh_hld无效）且（fifo pop阶段或者Arb未pipeline）

![req_o logic](/images/DW_axi结构与功能/image-61.png)

总结起来，W通道的交织有以下特性：

- fifo为空时可bypass，降低push->fifo_mst延迟
- slot管理交织的mstnum、状态
- 交织条件：不同mstnum之间、已发起mstnum的交织请求已被仲裁、被仲裁的mstnum至少完成1拍wdata传输

#### 1.2.5 Arbiter
从端口的AR/AW/W和主端口的B/R均包含Arbiter，在多对1传输的情况下进行仲裁。axi_bus支持4种仲裁方式：
- **DP**：固定优先级，静态编译参数。策略：高优先级优先，同优先级port index越小优先级越高
- **FCFS**：First Come First Service，先来先服务。策略：不使用外部配置优先级，仲裁器自己维护内部优先级。等待时间最长的请求优先级最高；当前被授权的客户端优先级被置为最低，其他未授权的请求优先级 +1。同一周期内同时请求时，编号最小的客户端优先获得授权
- **FAE**：Fair Among Equals，同优先级公平仲裁。策略：高优先级优先，同优先级之间公平轮转，共享带宽
- **QOS**：QoS动态优先级。策略：优先级来自请求端的 QoS 信号，实时动态变化，最高 QoS 优先级直接获得授权；优先级相同时，同优先级port index越小优先级越高

![Arbiter types](/images/DW_axi结构与功能/image-36.png)

**grant_r保持**：当未授权或者上次仲裁已经被接收时才进行下一次仲裁，仲裁保持的同时进行时序优化
![grant_r 1](/images/DW_axi结构与功能/image-40.png)
![grant_r 2](/images/DW_axi结构与功能/image-41.png)
![grant_r 3](/images/DW_axi结构与功能/image-39.png)
![grant_r 4](/images/DW_axi结构与功能/image-38.png)

获取最小值的模块DW_minmax来自dc的库，包含仿真model和综合synthetic_library
![DW_minmax](/images/DW_axi结构与功能/image-37.png)

主机在发起传输请求时保证了相同id不会被路由至不同slave，因此不同slave返回给同一master的事务不会存在相同id保序的需求，所以设计上不需要reorder buffer。

## 2. DW_axi功能

