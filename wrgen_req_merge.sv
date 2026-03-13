module wrgen_req_merge #(
    parameter int MERGE_NUM  = 2,
    parameter int DATA_WIDTH = 512,
    parameter int MASK_WIDTH = 64,
    parameter int ADDR_WIDTH = 34,
    parameter int ADDR_STEP  = 64
) (
    input  logic                                    clk,
    input  logic                                    rst_n,
    input  logic                                    in_vld,
    input  logic [ADDR_WIDTH-1:0]                   in_addr,
    input  logic [DATA_WIDTH-1:0]                   in_dat,
    input  logic [MASK_WIDTH-1:0]                   in_msk,
    input  logic                                    in_lst,
    output logic                                    in_rdy,
    output logic                                    out_vld,
    output logic [ADDR_WIDTH-1:0]                   out_addr,
    output logic [MERGE_NUM*DATA_WIDTH-1:0]         out_dat,
    output logic [MERGE_NUM*MASK_WIDTH-1:0]         out_msk,
    output logic                                    out_lst,
    input  logic                                    out_rdy
);

    localparam int CNT_WIDTH = $clog2(MERGE_NUM + 1);
    logic [CNT_WIDTH-1:0]                   cnt;
    logic                                   out_vld_reg;
    logic [ADDR_WIDTH-1:0]                  base_addr;
    logic [DATA_WIDTH-1:0]                  dat_buf [MERGE_NUM-1:0];
    logic [MASK_WIDTH-1:0]                  msk_buf [MERGE_NUM-1:0];
    logic                                   lst_reg;
    logic                                   is_cont;
    assign is_cont = (in_addr == (base_addr + cnt * ADDR_STEP));
    assign in_rdy = (~out_vld_reg) & ((cnt == '0) | is_cont);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_vld_reg <= 1'b0;
            cnt         <= '0;
            base_addr   <= '0;
            lst_reg     <= 1'b0;
        end else begin
            if (out_vld_reg) begin
                if (out_rdy) begin
                    out_vld_reg <= 1'b0; 
                    cnt         <= '0;   
                end
            end else begin
                if (in_vld) begin
                    if (cnt == '0) begin
                        base_addr  <= in_addr;
                        dat_buf[0] <= in_dat;
                        msk_buf[0] <= in_msk;
                        lst_reg    <= in_lst;
                        if (in_lst || (MERGE_NUM == 1)) begin
                            out_vld_reg <= 1'b1; 
                            cnt         <= 1'b1; 
                        end else begin
                            cnt         <= 1'b1;
                        end
                    end else begin
                        if (is_cont) begin
                            dat_buf[cnt] <= in_dat;
                            msk_buf[cnt] <= in_msk;
                            lst_reg      <= in_lst;
                            if (in_lst || (cnt == MERGE_NUM - 1)) begin
                                out_vld_reg <= 1'b1;
                                cnt         <= cnt + 1'b1;
                            end else begin
                                cnt         <= cnt + 1'b1;
                            end
                        end else begin
                            out_vld_reg <= 1'b1;
                        end
                    end
                end
            end
        end
    end
    assign out_vld  = out_vld_reg;
    assign out_addr = base_addr;
    assign out_lst  = lst_reg;

    always_comb begin
        out_dat = '0;
        out_msk = '0;
        for (int i = 0; i < MERGE_NUM; i++) begin
            if (i < cnt) begin
                out_dat[i*DATA_WIDTH +: DATA_WIDTH] = dat_buf[i];
                out_msk[i*MASK_WIDTH +: MASK_WIDTH] = msk_buf[i];
            end
        end
    end

endmodule