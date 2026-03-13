module maxpool_2x2 #(
    parameter int unsigned P_CH  = 4,
    parameter int unsigned N_CH  = 16,
    parameter int unsigned N_IW  = 64,
    parameter int unsigned A_BIT = 8
) (
    input  logic                  clk,
    input  logic                  rst_n,
    input  logic [P_CH*A_BIT-1:0] in_data,
    input  logic                  in_valid,
    output logic                  in_ready,
    output logic [P_CH*A_BIT-1:0] out_data,
    output logic                  out_valid,
    input  logic                  out_ready
);

    localparam int unsigned FOLD = N_CH / P_CH;
    localparam int unsigned N_OW = N_IW / 2;
    localparam int unsigned LB_DEPTH  = N_OW * FOLD;
    localparam int unsigned LB_AWIDTH = $clog2(LB_DEPTH);

    logic                      cntr_h;
    logic [$clog2(N_IW+1)-1:0] cntr_w;
    logic [$clog2(FOLD+1)-1:0] cntr_f;

    logic                      pipe_en;

    logic                      lb_we;
    logic [LB_AWIDTH-1:0]      lb_waddr;
    logic [P_CH*A_BIT-1:0]     lb_wdata;

    logic                      lb_re;
    logic [LB_AWIDTH-1:0]      lb_raddr;
    logic [P_CH*A_BIT-1:0]     lb_rdata;

    logic [P_CH*A_BIT-1:0]     pixel_buf [FOLD];
    logic [P_CH*A_BIT-1:0]     hmax_cur;
    logic [P_CH*A_BIT-1:0]     hmax_cur_d1;

    logic                      stage2_valid;

    wire [$clog2(N_OW+1)-1:0] ow_idx = cntr_w >> 1;

    wire stage2_can_accept = (~stage2_valid) | out_ready;

    assign in_ready = stage2_can_accept;
    assign pipe_en  = in_valid & in_ready;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < FOLD; i++) begin
                pixel_buf[i] <= '0;
            end
        end else if (pipe_en && (cntr_w[0] == 1'b0)) begin
            pixel_buf[cntr_f] <= in_data;
        end
    end

    assign hmax_cur = max_vec(pixel_buf[cntr_f], in_data);

    assign lb_waddr = ow_idx * FOLD + cntr_f;
    assign lb_raddr = ow_idx * FOLD + cntr_f;

    assign lb_we    = pipe_en && (cntr_h == 1'b0) && (cntr_w[0] == 1'b1);
    assign lb_wdata = hmax_cur;

    assign lb_re    = pipe_en && (cntr_h == 1'b1) && (cntr_w[0] == 1'b1) && stage2_can_accept;

    ram #(
        .DWIDTH  (P_CH * A_BIT),
        .AWIDTH  (LB_AWIDTH),
        .MEM_SIZE(LB_DEPTH)
    ) u_line_buf (
        .clk  (clk),
        .we   (lb_we),
        .waddr(lb_waddr),
        .wdata(lb_wdata),
        .re   (lb_re),
        .raddr(lb_raddr),
        .rdata(lb_rdata)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stage2_valid <= 1'b0;
            hmax_cur_d1  <= '0;
        end else begin
            if (stage2_can_accept) begin
                stage2_valid <= lb_re;
                if (lb_re) begin
                    hmax_cur_d1 <= hmax_cur;
                end
            end
        end
    end

    assign out_valid = stage2_valid;
    assign out_data  = max_vec(lb_rdata, hmax_cur_d1);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cntr_h <= 1'b0;
            cntr_w <= '0;
            cntr_f <= '0;
        end else if (pipe_en) begin
            if (cntr_f == FOLD - 1) begin
                cntr_f <= '0;
                if (cntr_w == N_IW - 1) begin
                    cntr_w <= '0;
                    cntr_h <= ~cntr_h;
                end else begin
                    cntr_w <= cntr_w + 1;
                end
            end else begin
                cntr_f <= cntr_f + 1;
            end
        end
    end

    function automatic logic [P_CH*A_BIT-1:0] max_vec(
        input logic [P_CH*A_BIT-1:0] a,
        input logic [P_CH*A_BIT-1:0] b
    );
        logic [A_BIT-1:0] a_ch, b_ch;
        begin
            for (int i = 0; i < P_CH; i++) begin
                a_ch = a[i*A_BIT+:A_BIT];
                b_ch = b[i*A_BIT+:A_BIT];
                max_vec[i*A_BIT+:A_BIT] = (a_ch < b_ch) ? b_ch : a_ch;
            end
        end
    endfunction

endmodule