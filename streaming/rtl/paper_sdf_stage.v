// Multiply BEFORE the BF: stage s applies the deferred twiddle of stage s-1.
// Stage zero uses the same multiplier for windowing, as in paper Figure 7.
// Each accepted token advances the feedback memory once. Fill and drain overlap.
module paper_sdf_stage #(parameter L=256, STAGE=0, DEPTH=128)(
 input clk,clear,ce,valid_in,
 input [31:0] din, input [15:0] window_coeff,
 output reg [31:0] dout, output reg valid_out);
localparam CW=$clog2(L);
reg [CW-1:0] pos;
reg warm;
wire compute=(pos & DEPTH)!=0;
reg [31:0] tw[0:1023];
initial $readmemh("twiddle_posit.mem",tw);
wire [9:0] address=(pos%(2*DEPTH))*(1024/(4*DEPTH));
wire rotate=(pos & (2*DEPTH))!=0;
wire [31:0] coefficient;
generate if(STAGE==0) begin
 assign coefficient={window_coeff,16'h0000};
end else begin
 assign coefficient=rotate ? tw[address] : 32'h40000000;
end endgenerate
wire [31:0] weighted,delayed,sum,diff;
paper_cmul mul(din,coefficient,weighted);
paper_bf bf(delayed,weighted,sum,diff);
paper_delay #(.DEPTH(DEPTH)) delay_buf(
 .clk(clk),.clear(clear),.en(ce && valid_in),
 .din(compute ? diff : weighted),.dout(delayed));
always @(posedge clk) begin
 if(clear) begin pos<=0; warm<=0; valid_out<=0; dout<=0; end
 else if(ce) begin
  valid_out<=valid_in && warm;
  if(valid_in) begin
   pos<=pos+1'b1;
   if(pos==DEPTH-1) warm<=1;
   dout<=compute ? sum : delayed;
  end
 end
end
endmodule
