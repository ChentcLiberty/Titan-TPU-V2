#!/bin/bash
# ═══════════════════════════════════════════════════════════════════
# Titan-TPU V2 环境配置
# 适配 tiny-tpu-v2 (17个SV模块)
# ═══════════════════════════════════════════════════════════════════

# License
export LM_LICENSE_FILE=27000@localhost.localdomain:/home/jjt/install/cadence/cadence.dat:/home/jjt/install/mentor/license/license.dat

# Synopsys 工具
export VCS_HOME=/home/jjt/install/synopsys/vcs/vcs/T-2022.06
export VERDI_HOME=/home/jjt/install/synopsys/verdi/verdi/T-2022.06
export DC_HOME=/home/jjt/install/synopsys/dc/syn/T-2022.03-SP2
export PATH=$VCS_HOME/bin:$VERDI_HOME/bin:$DC_HOME/bin:$PATH

# 项目路径
export TITAN_TPU_ROOT=/home/jjt/Titan_TPU_V2
export TINY_TPU_SRC=$TITAN_TPU_ROOT/_vendor/tiny-tpu-v2/src
export AXI_SRC=$TITAN_TPU_ROOT/_vendor/verilog-axi/rtl

echo "═══════════════════════════════════════════════════════════════════"
echo "✅ Titan-TPU V2 环境已加载"
echo "═══════════════════════════════════════════════════════════════════"
echo "   VCS:   $(which vcs 2>/dev/null || echo 'Not found')"
echo "   Verdi: $(which verdi 2>/dev/null || echo 'Not found')"
echo "   DC:    $(which dc_shell 2>/dev/null || echo 'Not found')"
echo ""
echo "   项目根目录: $TITAN_TPU_ROOT"
echo "   源码目录:   $TINY_TPU_SRC"
echo "═══════════════════════════════════════════════════════════════════"
