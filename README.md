# Titan-TPU V2

> 基于 tiny-tpu-v2 (1k stars, SystemVerilog)

## 快速开始

```bash
source env_setup.sh
cd sim/vcs
make pe
```

## 项目结构

```
Titan_TPU_V2/
├── _vendor/
│   ├── tiny-tpu-v2/src/   # 17个SV源文件
│   └── verilog-axi/       # AXI总线库
├── tb/tb_pe.sv            # PE测试
├── sim/vcs/Makefile       # VCS编译
└── env_setup.sh           # 环境配置
```

## 魔改计划

1. ECC SECDED (海思/海光)
2. Sparse 优化 (NV/AMD)
3. AXI 总线接口
