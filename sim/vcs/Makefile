VCS = vcs
PROJECT_ROOT = /home/jjt/Titan_TPU_V2
SRC_DIR = $(PROJECT_ROOT)/_vendor/tiny-tpu-v2/src
TB_DIR = $(PROJECT_ROOT)/tb
LOG_DIR = $(PROJECT_ROOT)/sim/logs

VCS_FLAGS = -full64 -sverilog -debug_access+all -timescale=1ns/1ps +v2k -notice

.PHONY: pe systolic check_pe clean help

pe:
	@mkdir -p $(LOG_DIR)
	@echo "🔧 编译 PE..."
	$(VCS) $(VCS_FLAGS) \
		$(SRC_DIR)/fixedpoint.sv \
		$(SRC_DIR)/pe.sv \
		$(TB_DIR)/tb_pe.sv \
		-o pe_sim -l $(LOG_DIR)/pe_compile.log
	@echo "🚀 运行仿真..."
	./pe_sim -l $(LOG_DIR)/pe_sim.log
	@echo "✅ 完成! 日志: $(LOG_DIR)/pe_sim.log"

check_pe:
	@mkdir -p $(LOG_DIR)
	$(VCS) $(VCS_FLAGS) -parse_only \
		$(SRC_DIR)/fixedpoint.sv \
		$(SRC_DIR)/pe.sv \
		-l $(LOG_DIR)/pe_parse.log
	@echo "✅ PE 语法检查通过!"

clean:
	rm -rf *_sim *.daidir csrc *.log *.key simv* ucli.key
	@echo "🧹 清理完成"

help:
	@echo "make pe       - 编译并测试 PE"
	@echo "make check_pe - 只检查语法"
	@echo "make clean    - 清理"
