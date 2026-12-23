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

**关键实现。** 对每个主端口分别为 AW 和 AR 做地址译码。配置先限定该端口可见的 Slave，访问地址再与这些 Slave 的地址区间比较，命中结果用于选择请求的目标端口。没有可见区间命中时，由 S0 收尾。写事务接收完对应的 W burst 后返回 B 通道 `DECERR`，读事务返回 `ARLEN + 1` 拍 `DECERR` 响应，最后一拍置 `RLAST`。本节的可见性矩阵说明了配置模型，文中未附 Decoder RTL。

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

**关键实现。** `act_ids_r`、`act_snums_r` 和 `act_counts_r` 共同构成按活跃 ID 分配的槽位表。请求在计数非零的槽位中匹配 ID，新 ID 则由空槽选择逻辑分配。槽位索引使用 one-hot 编码，`issued_slot_num_oh` 还要与 `tx_issued` 相与，实际发出事件才会增加计数。完成侧用 `cpl_tx_i` 和 `cpl_id_i` 命中活跃槽位并减计数。同槽同拍发出与完成时计数保持。

同一主端口、同一方向的 ID 在有未完成事务期间绑定一个目标 Slave。同 ID 换目标、每 ID 计数达到 `MAX_CA_ID`、新 ID 无空槽、共享层阻塞都可以触发 `mask_valid_o`。`waiting_for_tx_acc_r` 保护已出示但还没被接收的 VALID，`masked_tx_acc_by_pl_r` 记录流水级内部已接收但仍受屏蔽的事务。写地址侧另用 `act_ids_buffer` 按 AW 发出顺序存 ID，每笔 AW 占一项，供 W 侧恢复事务归属。

事务管理是Crossbar最核心的功能，idmask的设计也可也作为用户inhouse AXI接口的设计参考。
idmask核心信号如下：分别记录活跃的id、每个id对应的slave port num以及每个id的计数值。

![ID、目标端口和计数寄存器](/images/DW_axi结构与功能/image-1.png)

**cpl_slot_num_oh**：当前槽位对应的事务完成一次
![cpl_slot_num_oh](/images/DW_axi结构与功能/image-2.png)
**slot_id_match_oh**：当前槽位和当前事务匹配且存在在途事务
![slot_id_match_oh](/images/DW_axi结构与功能/image-4.png)
**freeslot_oh**：当前事务没有和任何槽位匹配，按照优先级从低到高选择1个无在途事务的槽位
![freeslot_oh](/images/DW_axi结构与功能/image-6.png)
**slot_inactive_oh**：当前槽位在途事务计数值为0
![slot_inactive_oh](/images/DW_axi结构与功能/image-5.png)
**issued_slot_num_oh**：槽位匹配或槽位不匹配但分配新槽位
![issued_slot_num_oh](/images/DW_axi结构与功能/image-7.png)

**act_count_r**更新策略：槽位匹配/分配新槽位，计数器要加1，槽位完成计数器减1，同时发生则保持
![act_count_r 更新](/images/DW_axi结构与功能/image-8.png)

**masked_tx_acc_by_pl_r** 记录受 mask 的事务已被流水级内部接收，解除 mask 时清除。
![masked_tx_acc_by_pl_r](/images/DW_axi结构与功能/image-23.png)

**waiting_for_tx_acc_r** 在 `valid_mskd` 有效、下游未就绪且事务尚未被流水级暂存时置位，随后保持到 `ready_i` 拉高。
![waiting_for_tx_acc_r](/images/DW_axi结构与功能/image-24.png)

**mask_valid_o**：valid屏蔽条件，纯组合逻辑，和valid_i同拍
- 当前事务id与槽位匹配，但是却映射到了另一个slave
- 或当前事务对应槽位计数器达到最大
- 或当前事务没有和任何槽位匹配且无法分配槽位
- 或共享层mask
- 且不是等待传输的状态

![mask_valid_o 逻辑](/images/DW_axi结构与功能/image-9.png)

**act_ids_buffer**：AW通道已经发送事务id缓冲区，无论是否相同id，均独占一个槽位；缓存id为了提供给W通道查询slave port
- 位宽AXI_ID_W*(MAX_UID*MAX_CA_ID+pipeline stages)，pipeline_stages是通道+Arbiter打拍级数总和（pipeline缓存事务命令的能力）

**act_ids_pointer_buffer**：id缓冲器指针
- 若缓冲深度为 `D`，指针索引范围为 `0` 到 `D - 1`，通常需要 `$clog2(D)` 位，深度为 1 时可保留 1 位或省去指针。截图中的写指针在 `tx_issued_valid` 时推进，在最后一项回绕到 0。

![AW 顺序缓冲写入事件](/images/DW_axi结构与功能/image-12.png)
![act_ids_pointer_buffer](/images/DW_axi结构与功能/image-13.png)
![通道及仲裁器流水级配置](/images/DW_axi结构与功能/image-14.png)

#### 1.2.3 主端口W通道数据路由

**关键实现。** AXI4 的 W 通道没有 WID。W 侧用读指针从 AW 的顺序缓冲取出 `id_dummy`，再用 `id_mux` 匹配 `act_ids_mux` 中的槽位。匹配同时要求该槽位的 `act_wcounts_nxt` 非零，命中后才能按槽位记录的 Slave 路由。`valid_lp` 用 `no_act_id` 阻止没有待处理 AW 记录时继续送 W，`mask_valid_o` 则在没有匹配槽位且尚未进入等待接收状态时屏蔽请求。

`issuedtx_slot_oh_mux` 把 AW 发出事件送入 W 侧计数，AW→W 路径可配置打拍。`wd_cpl_acc` 在有效末拍被接收时产生，也处理末拍已进入流水级、随后解除屏蔽的情况。完成事件和 ID 槽位匹配结果打拍后合成 `wd_cpl_acc_slot_oh`，代码注明完成路径打拍用于切断组合环。这样，即使旧事务还在等 B，只要该槽位的待传 W burst 已耗尽，新的 Early Write Data 就会等自己的 AW 建立路由。
W通道通过将事务与AW通道进行匹配来获取id/slave num，并且将id添加至payload中，然后向从端口发起传输请求。AW将issuedtx_slot_oh_mux、act_ids、act_sums、act_ids_buffer输入给W通道，W处理流程为：
**valid_lp** 由 `valid_i & ~no_act_id` 产生，槽位匹配由 `id_slot_match_oh` 单独判断。
![valid_lp](/images/DW_axi结构与功能/image-27.png)
**id_dummy**：从act_ids_buffer读取当前事务id
![id_dummy](/images/DW_axi结构与功能/image-15.png)
**issuedtx_slot_oh_mux**：AW给过来的id槽位onehot，目的是**提前**让W通道计数器加1
![issuedtx_slot_oh_mux](/images/DW_axi结构与功能/image-19.png)
**id_slot_match_oh**：根据id和计数器产生槽位onehot
![id_slot_match_oh](/images/DW_axi结构与功能/image-16.png)
**masked_tx_acc_by_pl_r**：当被mask的valid/last与下游握手时（并未真正握手）锁存状态，当不再mask时退出状态
![masked_tx_acc_by_pl_r](/images/DW_axi结构与功能/image-22.png)
**waiting_for_tx_acc_r** 在已出示的 VALID 等待 READY 时保持，避免后续重新屏蔽该拍。
![waiting_for_tx_acc_r](/images/DW_axi结构与功能/image-25.png)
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
- 本地计数在 W 末拍被接收后扣减。计数仍非零时，剩余 pending burst 来自已经发出的同 ID、同 Slave 的 AW，可沿用当前路由。计数归零后，新的 W 数据必须等待对应 AW 建立有效的槽位关系。

![act_wcounts](/images/DW_axi结构与功能/image-17.png)

#### 1.2.4 B/R通道响应路由

**关键实现。** 请求向下游发送时，将来源主端口编号 `mstnum` 与原始 AXI ID 一同编码到下游 ID。响应返回时，Slave 侧按扩展 ID 中的 `mstnum` 将 B/R 分流到对应的 Master，交付上游时恢复原始 BID/RID。同一个 Master 可能同时收到多个 Slave 的响应，由对应的 B/R Arbiter 选一路输出。B 握手完成一笔写事务，R 通道只在末拍握手时完成一笔读事务。本节基于架构图和响应完成判断截图整理，具体 ID 位域以生成配置为准。
事务从主端口路由至从端口时，会将master port添加至事务id，待从端口事务返回时，从id中剥离到master port，然后向对应的主端口进行路由。

#### 1.2.5 从端口事务管理

**关键实现。** 从端口按方向维护面向目标 Slave 的总在途数。地址侧用 `tx_accepted = grant_o & ready_i` 记录被接收的请求，响应侧用 `cpl_tx_o` 记录返回完成事件，其中 R 要额外满足 LAST。计数逻辑对 `{cpl_tx_r, tx_accepted}` 编码，单独接收时加一、单独完成时减一、两者同时发生或同时未发生时保持。共享通道配置下，最大在途限制由共享地址通道逻辑负责。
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

#### 1.2.6 从端口写数据保序WRORDER

**关键实现。** 主端口先解决一笔 W burst 应该去哪个 Slave，WRORDER 再解决同一个 Slave 应该先收哪个 Master 的 W burst。AW 接收顺序决定待传 Master 编号的 FIFO 顺序。队首 Master 的首拍获准并被接收时弹出 FIFO，由活跃槽位继续保存 Master 编号，直到末拍完成才释放槽位。AXI4 模式下只允许一个 burst 占用这条 W 通道，单拍 burst 可以在首拍同时完成。

`firstpnd_mst_mux` 控制 FIFO 为空时能否直接选用 AW 传来的 `issued_mstnum_i`。`can_send_vld_frm_aw` 进一步判断该 Master 的 WVALID、可用槽位和仲裁配置，决定是否可以同拍发起 W 请求。受限的旁路条件避免把 AW 和 W 仲裁器串成过长的组合路径。下文的多活跃槽位逻辑用于支持写交织的配置。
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

**fifo push_n** 在收到 AW 的 `issued_tx_i` 且未采用直接发起 W 请求的旁路时，将 `issued_mstnum_i` 写入待传首拍 FIFO。实例化的 FIFO 深度为 `MAX_FAC`。
![AW 发出事件](/images/DW_axi结构与功能/image-44.png)
![FIFO push 逻辑](/images/DW_axi结构与功能/image-43.png)
![FIFO 实例化](/images/DW_axi结构与功能/image-47.png)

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
- 走 FIFO 时在 `pop & !cpl_tx_i` 成立时分配。
- 走旁路时在 `can_send_vld_frm_aw & (!cpl_tx_i | (PL_ARB == 1))` 成立时分配。仲裁器有流水级时，同拍的完成事件可能来自上一笔事务。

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
- 同一槽位同拍没有事件，或同时出现新事务和完成事件时，活跃位保持。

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

#### 1.2.7 Arbiter

**关键实现。** Master 侧 B/R 和 Slave 侧 AW/AR/W 分别在各自的输出端口汇聚请求，其中 W 的候选请求先经过 WRORDER 约束。仲裁策略决定候选端口的优先级，`grant_r`、`bus_grant_r` 和 `grant_index_r` 保存流水仲裁结果。流水模式下由 `apl_gi_update` 在没有旧授权或 `take_grant_i` 允许时更新。多周期模式还受仲裁窗口控制。等待下游接收期间保持选路，确保 VALID 已出示后的 payload 稳定。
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

### 1.3 Crossbar的关键设计方法

1. **在入口译码，在出口仲裁。** 每个 Master 独立将 AW/AR 译码成目标 Slave，每个 Slave 只在发往自己的请求之间仲裁。响应方向按 `mstnum` 分流，在目标 Master 侧仲裁。这样，互不争用同一出口的事务可以并行推进。
2. **用 ID 槽位维护顺序和容量。** 每个请求方向维护活跃 ID、目标端口和在途数。从同一 Master 发出的同方向、同 ID 事务，在旧目标的事务完成前持续绑定该目标。结合目标 Slave 对同 ID 响应的保序，可省去这里用于跨 Slave 同 ID 响应的重排序缓冲。入口还限制活跃 ID 数和每 ID 在途数，出口独立限制 Slave 能承接的在途总数。
3. **分别维护 W 的目标和顺序。** Master 侧按 AW 顺序恢复 W 所属 ID，再用独立 W 计数和 ID 槽位确定目标。Slave 侧按本端口收到 AW 的顺序选择写数据来源，并在 AXI4 下保持同一 burst 直到末拍。这两层约束分别覆盖一主多从和多主一从。
4. **在各自的接口事件上更新状态。** AW/AR 发出或接收、W 末拍接收、B 握手或 R 末拍握手分别推进对应的缓冲、槽位和计数器。上游状态和下游状态可能隔着流水级，各自使用本级事件。对同拍发出和完成显式处理，避免重复计数。
5. **把反压和时序纳入选路。** VALID 已出示后保持选路和 payload，直到 READY 接收。流水寄存器可切断长路径，空队列旁路可减少首拍延迟，两者由配置共同决定。核对实现时，可以沿着 Early W、同 ID 换 Slave、单拍 burst、响应反压及同拍发出与完成这几类场景检查状态转移。

## 2. DW_axi功能

本章依据 Synopsys《DesignWare DW_axi Databook》4.01a（2014 年 10 月），以 AXI4 集成为主。第 1 章解释 RTL 如何实现选路和事务状态，本章从配置和接口行为出发，说明这些机制何时起作用。页码使用手册印刷页码。

### 2.1 地址映射、端口可见性与错误响应

地址译码由地址区间和 Master 对 Slave 的可见性共同决定。内部译码按读写方向分别处理请求。每个 Slave 在每套地址图中最多可配置 8 个不连续的 region，区间边界按 4 KiB 对齐。两个 Slave 可以使用重叠地址，但同一 Master 在同一地址模式下只能看见其中一个。例如，两个处理器都可访问地址 `0x0000_0000`，各自通过可见性配置访问自己的本地 SRAM。

启用 `AXI_REMAP_EN` 后，`remap_n = 0` 选择 Boot 地址图，`remap_n = 1` 选择 Normal 地址图。同一个地址可以在启动时指向 ROM，在正常运行时指向 RAM。启用 `AXI_HAS_XDCR` 后，读写地址层使用外部译码，外部逻辑必须组合产生与 DW_axi 端口编号一致的 Slave 编号。

未映射地址、访问不可见的 Slave，以及启用 TrustZone 支持后向安全 Slave 发出的非安全请求，都由内部默认 Slave S0 处理。读 burst 每拍返回零数据和 `RRESP = DECERR`，末拍置 `RLAST`。写 burst 的数据被丢弃，在 W burst 完成后返回 `BRESP = DECERR`。

*手册 §3.5–3.7，pp. 52–58。*

### 2.2 通道拓扑、仲裁与流量并行

默认 MAMD 架构为 AW、AR、W、R、B 提供专用通道路径。请求在目标 Slave 的通道上竞争，响应在目标 Master 的通道上竞争。图 3-1 给出专用层的基本结构。混合架构允许把部分 Master–Slave 链路按通道合入共享层。低带宽链路可以共享仲裁和传输资源，高带宽链路保留独立路径。同一共享资源上的流量会竞争，即使它们访问不同目标。各外部端口仍保留自己的 VALID/READY。

第 1.2.7 节给出了仲裁策略及其 RTL 实现。配置时需要分别考虑争用位置与优先级策略。例如，两个 Master 访问同一 Slave 的 AR 需要仲裁，而来自两个 Slave、返回同一 Master 的 R 在响应侧仲裁。AXI4 的 W 来源还受 AW 授权顺序约束。S0 在 B/R 响应仲裁中使用最低优先级。图 3-3 展示了同一个 AR 通道内混用专用层与共享层的例子。

*手册 §3.3–3.4、§3.8，pp. 43–52、59–64。*

### 2.3 Outstanding、响应路由与写数据顺序

| 限制位置 | 配置或状态 | 生效条件 |
| --- | --- | --- |
| Master 的 AR/AW | `AXI_MAX_URIDA_M(x)` / `AXI_MAX_UWIDA_M(x)` | 同时活跃的不同 ARID/AWID 数达到上限后，新的 ID 等待空槽 |
| Master 的 AR/AW | `AXI_MAX_RCA_ID_M(x)` / `AXI_MAX_WCA_ID_M(x)` | 某个 ID 的在途事务数达到上限后，该 ID 的新事务等待完成事件 |
| Master 的 AR/AW | 活跃 ID 对应的目标 Slave | 同方向、同 ID 的请求切换目标时，等待旧目标的同 ID 事务完成 |
| Slave 的 AR/AW | 该端口配置的读写 Forwarding 能力 | 相应方向的总在途数达到上限后，等待已发事务完成 |

下游 AWID/ARID 通过高位附加来源 Master 编号区分不同 Master 使用的相同原始 ID。按手册公式，`AXI_SIDW = AXI_MIDW + ceil(log2(AXI_NUM_MASTERS))`。例如 4 个 Master、上游 ID 宽度为 6 位时，下游 ID 宽度为 8 位。R/B 通过高位选回原 Master，并向它返回原始 ID。

以同一 Master 的读请求为例，假设槽位和目标端口都有空余：

| 请求 | 当前已有 `ARID=3 → S1` 在途时的行为 |
| --- | --- |
| `ARID=3 → S1` | 可以继续发往 S1，受每 ID 在途上限约束 |
| `ARID=3 → S2` | 等待此前发往 S1 的同 ID 事务都完成 |
| `ARID=4 → S2` | 可以并行发出，受活跃 ID 数与 S2 容量约束 |

这条保序规则在地址入口消除跨 Slave 的同 ID 响应重排需求。不同 ID 的读数据默认可交织返回。`AXI_RI_LIMIT_M(x) = 1` 可将指定 Master 的读交织深度限制为 1，只走共享 R 层的 Master 无法使用该功能。配套 Slave 的响应行为也要核对，手册给出的稳妥做法是让向此类 Master 返回数据的 Slave 禁止读数据交织。

AXI4/ACE-Lite 的 W 通道没有 WID，DW_axi 通过 AWID 顺序缓冲确定当前 W burst 的归属，Slave 侧写交织深度固定为 1。AXI3 使用 WID 匹配此前的写命令，允许的交织深度由配置和目标 Slave 能力决定。Early Write Data 依赖接口类型及流水配置。手册明确指出，AXI4 并非所有配置都支持 Master 提前发送 W，集成时应按生成配置检查首拍 W 与 AW 的握手关系。

*手册 §3.1–3.2、§3.10–3.16，pp. 41–43、66–76。*

### 2.4 多片互联与死锁处理

多片 DW_axi 可以通过互联端口级联。支持双向命令时，远端 DW_axi 的连接在本地表现为一个可到达的 Slave 端口，来自远端的请求则从互联 Master 端口进入。地址图和可见性需要覆盖本地及远端目标。对于连接同一远端 Tile 的本地互联 Master 与 Slave，手册建议将两者配置为互不可见，以切断可能形成的组合回路。

| 机制 | 触发条件 | DW_axi 的处理 |
| --- | --- | --- |
| 同 ID 跨 Slave 保序 | 同一 Master 的同方向、同 ID 请求要切换目标 | 阻塞新地址请求，直到旧目标的同 ID 事务全部完成 |
| 多片写数据死锁预防 | Master 向配置为非本地的 Slave 发出写事务后，请求切到另一目标 | 保持原目标，直到当前非本地事务的最后一个 W 数据拍发出，允许地址再切换目标 |
| 超时告警 | 检测窗口开始时某个 ID 有在途事务，且窗口内没有该 ID 的事务完成 | 置位 `dlock_irq`，输出相关 Master、Slave、ID 和读写方向，用于定位 |

多片预防通过 `AXI_ACC_NON_LCL_SLV_S(j)` 标记通向其他 Tile 的 Slave 端口。这里的切换释放点是 **W 末拍发出**，同 ID 保序的释放点是 **事务完成**，写事务对应 B 握手。两条约束可以同时生效。

超时告警由 `AXI_DLOCK_NOTIFY_EN` 启用，一个窗口为 `AXI_DLOCK_TIMEOUT + 1` 拍。它以 ID 是否在窗口内取得完成进展来判断，告警本身不会替事务生成响应。图 3-17 给出了一个事务错过当前窗口起点、在下一窗口触发告警的例子。

*手册 §3.11、§3.17–3.20，pp. 67–69、76–84。*

### 2.5 流水与时序配置

五个 AXI 通道通过各自的 `AXI_*_TMO` 参数选择时序模式。这里的正向指 payload 和 VALID 从源到目的端，反向指 READY 返回源端。对 R/B 来说，数据源在 Slave 侧。

| 模式 | 正向路径 | READY 路径 | 主要取舍 |
| --- | --- | --- | --- |
| Combinatorial | 组合 | 组合 | 通道寄存器开销最低，关键路径较长 |
| Forward Registered | 打拍 | 保留组合反压路径 | 缩短正向路径，需检查 READY 的回传时序 |
| Fully Registered | 打拍 | 切断端到端组合路径 | 两级 payload 缓冲用于维持吞吐，寄存器开销更大 |

时序模式之外，仲裁器后可加流水级，把仲裁计算与后续选择逻辑分开。多周期仲裁给仲裁器更多时钟周期计算，会增加仲裁等待并降低通道吞吐。AW→W 路径默认打拍，`AXI_REG_AW_W_PATHS = 0` 可省去这一拍，同时会延长写地址到写数据选路的组合路径。跨 Tile 或模块边界可外接 `DW_axi_rs`，按实际关键路径决定切断方向。手册图 3-19、3-20、3-22 和 3-24 可以对照这些模式的组合路径。

*手册 §3.21，pp. 85–95。*

### 2.6 QoS 限流与优先级

QoS Controller 由入口限流和出口仲裁两部分组成。限流器在 Master 的 AW/AR 上决定请求何时具备放行资格，QoS 仲裁器在 Slave 的 AW/AR 上依据 QoS 值从候选请求中选一路。下面以读通道为例，写地址通道有对应机制。

```text
Master A 的 AR → A 的限流器 ─┐
                            ├→ 目标 Slave 的 AR QoS 仲裁器 → Slave AR
Master B 的 AR → B 的限流器 ─┘
```

| 配置项 | 作用 |
| --- | --- |
| Transaction Rate | 定义令牌生成速率，每接收一笔地址请求消耗一个令牌 |
| Burstiness | 定义空闲期间可积累的令牌数，允许流量在空闲后短时间集中进入 |
| Peak Rate | 限制累积令牌的消耗速度，约束短时请求峰值 |
| Slave Ready Dependency | 使令牌生成与下游接收进展相关，在已生成令牌尚未消耗时暂停继续积累 |

例如，把 Transaction Rate 设为每 64 拍 1 个令牌，Burstiness 设为 4。足够长的空闲后能积累 4 个令牌。若 Peak Rate 为每 32 拍 1 笔，这批请求也须按峰值限制分开放行。令牌计量单位是地址事务，实际数据带宽还取决于 burst 长度和下游反压。手册将 QoS 标为 source-only 功能，寄存器和 APB 编程流程见第 6、7 章。

*手册 §3.23、§6.3、§7.2–7.3，pp. 100–105、201–202、206–212。*

### 2.7 低功耗握手与 ACE-Lite

启用 `AXI_LOWPWR_HS_IF` 后，系统低功耗控制器拉低 `csysreq` 请求进入低功耗，DW_axi 通过 `csysack` 应答。控制器还要看 `cactive`。当它持续满足 `AXI_LOWPWR_NOPX_CNT` 设定的无在途条件后，DW_axi 拉低 `cactive`。三个信号均为低并在时钟上升沿被采样时，才进入低功耗状态。低功耗期间，Master 侧的 AWREADY、WREADY、ARREADY 保持低。退出时恢复时钟，由控制器拉高 `csysreq`，DW_axi 拉高 `csysack` 应答。APB 访问应在 DW_axi 退出低功耗后进行。

`AXI_INTERFACE_TYPE = ACELITE` 会增加地址通道上的 SNOOP、DOMAIN 和 BAR 信号。该版本的 DW_axi 将 SNOOP 与 DOMAIN 随地址 payload 透传给 Slave。Barrier 事务在此版本中不受支持，Master 侧 `AWBAR`、`ARBAR` 应驱动为零。AXI3 锁定访问和独占访问的行为见手册 §3.9，DW_axi 对独占请求按普通请求转发，最终结果由目标 Slave 处理。

*手册 §3.9、§3.22、§3.24，pp. 65–66、95–99、105。*
