# PE 模块仿真失败 Debug 心得

## 问题概述

**初始现象：** PE (Processing Element) 模块仿真失败，输出 `psum_out = 0x0000`，期望值为 `0x0200`。

**测试场景：**
- 输入：`pe_input_in = 0x0200` (2.0)
- 权重：`weight = 0x0100` (1.0)
- 部分和输入：`pe_psum_in = 0x0000` (0.0)
- 期望输出：`psum_out = 0x0200` (2.0 × 1.0 + 0.0 = 2.0)
- 实际输出：`psum_out = 0x0000`

---

## Debug 过程详解

### 第一阶段：初步分析 - 发现 RTL 代码问题

**步骤 1：查看仿真日志**

初始日志显示：
```
[T4] valid_in=1, input_in=0x0200, weight_active=0x0100, psum_in=0x0000
     mult_out=0x0200, mac_out=0x0200 | psum_out=0x0000
```

**关键发现：**
- 乘法器输出 `mult_out = 0x0200` ✅ 正确
- MAC 输出 `mac_out = 0x0200` ✅ 正确
- 但最终输出 `psum_out = 0x0000` ❌ 错误

**结论：** 组合逻辑计算正确，问题在于寄存器赋值。

---

**步骤 2：检查 PE 源码**

查看 `pe.sv` 第 55-92 行的 always_ff 块：

```systemverilog
always_ff @(posedge clk or posedge rst) begin
    if (rst || !pe_enabled) begin
        // 复位逻辑
        pe_input_out <= 16'b0;
        weight_reg_active <= 16'b0;
        // ... 其他信号
        // ❌ 问题1：缺少 pe_psum_out 的初始化
    end else begin
        pe_valid_out <= pe_valid_in;

        if (pe_valid_in) begin
            pe_input_out <= pe_input_in;
            pe_psum_out <= mac_out;  // 第82行：正确赋值
        end else begin
            pe_valid_out <= 0;
            pe_psum_out <= 16'b0;    // ❌ 问题2：错误清零！
        end
    end
end
```

**发现的问题：**

1. **问题1：复位逻辑缺少 `pe_psum_out` 初始化**
   - 导致 `pe_psum_out` 初始值为 `0xxxxx`（未定义）

2. **问题2：在 `valid_in=0` 时错误清零 `pe_psum_out`**
   - 违反了寄存器保持语义
   - 在 T4 时刻 `valid_in=1` 时正确赋值
   - 但在 T5 时刻 `valid_in=0` 时被清零
   - 导致输出丢失

**修复方案：**
```systemverilog
// 修复1：添加复位初始化
if (rst || !pe_enabled) begin
    pe_psum_out <= 16'b0;  // 添加这一行
    // ... 其他信号
end

// 修复2：删除错误的清零逻辑
if (pe_valid_in) begin
    pe_psum_out <= mac_out;
end else begin
    pe_valid_out <= 0;
    // 删除：pe_psum_out <= 16'b0;
    // 保持 psum_out 的值
}
```

---

### 第二阶段：深入调试 - 发现时序问题

**步骤 3：修复后重新测试，问题依然存在**

修复 RTL 代码后，仿真仍然失败！添加详细调试输出：

```systemverilog
// 在 PE 内部添加调试输出
if (pe_valid_in) begin
    pe_psum_out <= mac_out;
    $display("  [PE] valid_in=1, assigning psum_out <= mac_out (0x%04h)", mac_out);
end
```

**关键发现：**
```
[PE] valid_in=1, assigning psum_out <= mac_out (0x0000)  ← PE 内部看到 mac_out=0x0000
[T4] valid_in=1, input_in=0x0200, ...
     mult_out=0x0200, mac_out=0x0200 | ...               ← 测试平台看到 mac_out=0x0200
```

**震惊的发现：同一个信号 `mac_out`，在同一个时钟周期，不同的地方看到的值不同！**

---

**步骤 4：添加独立监控模块**

为了确认这个现象，在 PE 内部添加独立的监控：

```systemverilog
// 在 always_ff 块外部添加监控
always @(posedge clk) begin
    if (!rst && pe_enabled) begin
        $display("  [PE-MONITOR] At clock edge: mult_out=0x%04h, mac_out=0x%04h",
                 mult_out, mac_out);
    end
end
```

**日志输出：**
```
[PE-MONITOR] At clock edge: mult_out=0x0000, mac_out=0x0000  ← 第一次调用
[PE] valid_in=1, assigning psum_out <= mac_out (0x0000)
[T4] valid_in=1, ...
     mult_out=0x0200, mac_out=0x0200 | ...
[PE-MONITOR] At clock edge: mult_out=0x0200, mac_out=0x0200  ← 第二次调用！
```

**关键发现：PE-MONITOR 在同一个时钟边沿被调用了两次，且两次看到的值不同！**

这说明：**在同一个时钟边沿内，组合逻辑的值在变化！**

---

**步骤 5：理解 SystemVerilog 事件调度机制**

**SystemVerilog 的事件区域（Event Regions）：**

1. **Active Region**：执行阻塞赋值、always 块、$display 等
2. **Inactive Region**：执行 `#0` 延迟
3. **NBA Region**：执行非阻塞赋值的更新
4. **Observed Region**：执行 $monitor 等

**在时钟边沿时的执行顺序：**

```
时钟上升沿触发
    ↓
Active Region:
    1. 执行所有 @(posedge clk) 的 always 块
    2. 执行 initial 块中的阻塞赋值（如果有）
    3. 组合逻辑更新（可能在 always 块执行过程中或之后）
    ↓
Inactive Region:
    执行 #0 延迟
    ↓
NBA Region:
    更新所有非阻塞赋值 (<=)
```

**问题根源：**

测试平台使用阻塞赋值设置输入：
```systemverilog
pe_input_in = 16'h0200;  // 阻塞赋值
@(posedge clk);          // 等待时钟边沿
```

在时钟边沿时：
1. PE 的 `always_ff` 执行（在 Active Region）
2. 此时组合逻辑还没有更新（或正在更新）
3. PE 采样到旧值 `mac_out = 0x0000`
4. 组合逻辑更新完成
5. 测试平台的 `always` 执行，看到新值 `mac_out = 0x0200`

**这是 SystemVerilog 的已知问题：在同一个时间步内，不��� always 块的执行顺序和组合逻辑的更新时机是不确定的！**

---

### 第三阶段：最终解决 - 修复测试平台

**步骤 6：尝试多种解决方案**

**尝试1：添加时序延迟**
```systemverilog
pe_input_in = 16'h0200;
#1;  // 添加 1ns 延迟
@(posedge clk);
```
**结果：** 失败，问题依然存在。

**尝试2：在时钟边沿之后设置输入**
```systemverilog
@(posedge clk);  // 先等待时钟边沿
pe_input_in = 16'h0200;  // 然后设置输入
@(posedge clk);  // 在下一个时钟边沿采样
```
**结果：** 失败，`pe_valid_in` 的时序仍然不对。

**尝试3：使用 #0 延迟**
```systemverilog
@(posedge clk);
#0;  // 移到 Inactive Region
pe_input_in = 16'h0200;
@(posedge clk);
```
**结果：** 部分改善，但 `pe_valid_in` 时序仍有问题。

---

**步骤 7：最终解决方案 - 使用非阻塞赋值**

**关键洞察：** 在测试平台中使用非阻塞赋值 `<=` 而不是阻塞赋值 `=`。

**修复后的测试平台：**
```systemverilog
// 使用非阻塞赋值设置输入
pe_input_in <= 16'h0200;
pe_psum_in <= 16'h0000;
pe_valid_in <= 1;
@(posedge clk);  // PE 在这个时钟边沿采样
pe_valid_in <= 0;
```

**为什么这样有效：**

1. **非阻塞赋值在 NBA Region 更新**
   - 在当前时间步的 Active Region 结束后
   - 在下一个时间步开始之前

2. **时序正确性**
   - T3 时刻：执行非阻塞赋值（调度更新）
   - T3 和 T4 之间：NBA Region 更新信号值
   - T4 时钟边沿：PE 采样到正确的输入值
   - 此时组合逻辑已经稳定

3. **符合硬件时序**
   - 输入信号在时钟边沿之前稳定（建立时间）
   - 组合逻辑有足够时间传播
   - 寄存器在时钟边沿采样稳定的值

**测试结果：**
```
psum_out = 0x0200 (expected 0x0200)
PASS!
```

✅ **问题完全解决！**

---

## 问题本质总结

### 1. RTL 代码问题

**问题：** 寄存器在不应该清零的时候被清零

**根本原因：** 对 SystemVerilog 寄存器语义理解不足
- 寄存器应该保持上一次的值，除非显式赋值
- 不应该在 `valid=0` 时清零输出寄存器

**教训���**
- 寄存器只在需要更新时赋值
- 复位时必须初始化所有寄存器
- 理解"保持"语义：不赋值 = 保持原值

---

### 2. 测试平台时序问题

**问题：** 阻塞赋值导致的事件调度顺序问题

**根本原因：** 对 SystemVerilog 事件调度机制理解不足
- 阻塞赋值和 always 块在同一个 Active Region 执行
- 组合逻辑的更新时机不确定
- 不同 always 块看到的信号值可能不同

**教训：**
- 测试平台应该使用非阻塞赋值设置输入
- 理解事件区域：Active → Inactive → NBA
- 模拟真实硬件的建立时间和保持时间

---

## 以后写 RTL 和 Testbench 的注意事项

### RTL 设计规范

1. **寄存器初始化**
   ```systemverilog
   always_ff @(posedge clk or posedge rst) begin
       if (rst) begin
           // ✅ 必须初始化所有寄存器
           output_reg <= '0;
           state_reg <= IDLE;
       end
   end
   ```

2. **寄存器保持语义**
   ```systemverilog
   // ❌ 错误：不必要的清零
   if (valid) begin
       output_reg <= data;
   end else begin
       output_reg <= '0;  // 错误！
   end

   // ✅ 正确：保持原值
   if (valid) begin
       output_reg <= data;
   end
   // 不赋值 = 保持原值
   ```

3. **避免重复赋值**
   ```systemverilog
   // ❌ 错误：同一个信号被赋值两次
   always_ff @(posedge clk) begin
       valid_out <= valid_in;  // 第一次赋值
       if (condition) begin
           valid_out <= 0;     // 第二次赋值会覆盖第一次
       end
   end

   // ✅ 正确：使用 if-else 结构
   always_ff @(posedge clk) begin
       if (condition) begin
           valid_out <= 0;
       end else begin
           valid_out <= valid_in;
       end
   end
   ```

4. **组合逻辑完整性**
   ```systemverilog
   // ✅ 确保所有分支都有赋值，避免 latch
   always_comb begin
       case (state)
           STATE_A: output = value_a;
           STATE_B: output = value_b;
           default: output = '0;  // 必须有 default
       endcase
   end
   ```

---

### Testbench 设计规范

1. **使用非阻塞赋值设置输入**
   ```systemverilog
   // ❌ 错误：阻塞赋值可能导致时序问题
   initial begin
       input_signal = 8'hAA;
       @(posedge clk);
   end

   // ✅ 正确：非阻塞赋值确保正确的事件调度
   initial begin
       input_signal <= 8'hAA;
       @(posedge clk);
   end
   ```

2. **遵循建立时间和保持时间**
   ```systemverilog
   // ✅ 标准模式：在时钟边沿之前设置输入
   initial begin
       @(posedge clk);
       input_signal <= 8'hAA;  // 在时钟边沿之后设置
       @(posedge clk);         // 在下一个时钟边沿采样
       // 此时 DUT 已经采样到正确的值
   end
   ```

3. **添加详细的调试输出**
   ```systemverilog
   // ✅ 在关键位置添加 $display
   always @(posedge clk) begin
       $display("[T%0d] input=%h, output=%h, state=%s",
                cycle, input_signal, output_signal, state.name());
   end
   ```

4. **使用 $monitor 监控信号变化**
   ```systemverilog
   initial begin
       $monitor("Time=%0t: signal=%h", $time, signal);
   end
   ```

5. **检查输出的时机**
   ```systemverilog
   // ❌ 错误：在设置输入的同一个周期检查输出
   input_signal <= 8'hAA;
   @(posedge clk);
   assert(output_signal == expected);  // 可能太早

   // ✅ 正确：等待足够的时钟周期
   input_signal <= 8'hAA;
   repeat(2) @(posedge clk);  // 等待流水线延迟
   assert(output_signal == expected);
   ```

---

### 调试技巧

1. **分层调试**
   - 先检查组合逻辑（mult_out, mac_out）
   - 再检查时序逻辑（寄存器赋值）
   - 最后检查测试平台时序

2. **添加内部信号监控**
   ```systemverilog
   // 在 DUT 内部添加调试输出
   always @(posedge clk) begin
       $display("  [DUT-INTERNAL] state=%s, counter=%d", state.name(), counter);
   end
   ```

3. **使用波形查看器**
   - 生成 VCD 或 FSDB 波形文件
   - 使用 GTKWave 或 Verdi 查看时序
   - 精确分析信号变化时刻

4. **理解仿真器的事件调度**
   - 阅读 IEEE 1800 标准（SystemVerilog LRM）
   - 理解 Active、Inactive、NBA 等事件区域
   - 使用 `$display` 观察执行顺序

5. **对比期望和实际**
   - 画出时序图，标注期望的信号变化
   - 对比仿真日志，找出差异
   - 分析差异的根本原因

---

## 关键收获

1. **SystemVerilog 不是软件编程**
   - 代码描述的是硬件行为，不是顺序执行的指令
   - 必须理解并发执行、事件调度、时序约束

2. **时序是硬件设计的核心**
   - 建立时间、保持时间不是可选的，是必须的
   - 组合逻辑延迟是真实存在的
   - 测试平台必须模拟真实的时序约束

3. **调试需要系统性方法**
   - 不要盲目修改代码
   - 添加详细的调试输出
   - 理解问题的根本原因
   - 验证修复方案的正确性

4. **文档和注释很重要**
   - 记录设计决策和时序约束
   - 注释关键的时序逻辑
   - 为未来的自己和他人留下清晰的说明

---

## 面试要点

当被问到"描述一次复杂的 debug 经历"时，可以这样回答：

**问题背景：**
"在开发 TPU 的 PE 模块时，遇到了一个仿真失败的问题。MAC 计算结果正确，但输出寄存器始终为 0。"

**分析过程：**
"我首先检查了组合逻辑，发现计算是正确的。然后检查 RTL 代码，发现了两个问题：一是寄存器在不应该清零的时候被清零，二是复位逻辑缺少初始化。"

**深入调查：**
"修复 RTL 后问题依然存在。我添加了详细的调试输出，发现同一个信号在同一个时钟周期，不同的地方看到的值不同。这让我意识到是 SystemVerilog 的事件调度问题。"

**解决方案：**
"我深入研究了 SystemVerilog 的事件区域机制，发现测试平台使用阻塞赋值导致时序不正确。最终通过使用非阻塞赋值解决了问题。"

**收获：**
"这次经历让我深刻理解了硬件时序的重要性，以及 SystemVerilog 事件调度机制。我学会了系统性的调试方法，不仅要修复表面问题，更要理解根本原因。"

---

## 参考资料

1. IEEE 1800-2017: SystemVerilog Language Reference Manual
2. "SystemVerilog for Verification" by Chris Spear
3. "Writing Testbenches: Functional Verification of HDL Models" by Janick Bergeron
4. Synopsys VCS User Guide

---

**日期：** 2026-01-17
**作者：** Debug 过程记录
**状态：** 问题已解决 ✅
