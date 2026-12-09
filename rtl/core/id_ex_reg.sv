module id_ex_reg
    import cpu_id_pkg::*;
(
    input  logic        clk,
    input  logic        rst,
    input  logic        ex1_allowin_i,
    input  logic        redirect_i,
    input  logic        trap_flush_i,
    input  logic        valid_i,
    input  logic        wb_wen_i,
    input  logic [4:0]  wb_rd_i,
    input  logic [31:0] wb_wdata_i,

    input  id_ex_data_t id_data_i,
    input  id_ex_ctrl_t id_ctrl_i,

    output logic        valid_o,
    output id_ex_data_t id_ex_data_o,
    output id_ex_ctrl_t id_ex_ctrl_o
);

    always_ff @(posedge clk) begin
        if (rst) begin
            valid_o <= 1'b0;
        end else begin
            if (redirect_i || trap_flush_i) begin
                valid_o <= 1'b0;
            end else if (ex1_allowin_i) begin
                valid_o <= valid_i;
            end

            if (ex1_allowin_i) begin
                id_ex_data_o <= id_data_i;
                id_ex_ctrl_o <= id_ctrl_i;

                // 同周期 WB 写回本地旁路
                if (valid_i && wb_wen_i && (wb_rd_i != 5'd0) && (wb_rd_i == id_data_i.rs1))
                    id_ex_data_o.rs1_val <= wb_wdata_i;
                if (valid_i && wb_wen_i && (wb_rd_i != 5'd0) && (wb_rd_i == id_data_i.rs2))
                    id_ex_data_o.rs2_val <= wb_wdata_i;
            end else if (valid_o && wb_wen_i && (wb_rd_i != 5'd0)) begin
                // 停顿等待期间如果生产者退休，刷新驻留源操作数
                if (wb_rd_i == id_ex_data_o.rs1)
                    id_ex_data_o.rs1_val <= wb_wdata_i;
                if (wb_rd_i == id_ex_data_o.rs2)
                    id_ex_data_o.rs2_val <= wb_wdata_i;
            end
        end
    end

endmodule
