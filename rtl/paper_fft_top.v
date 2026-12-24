// FFT-only posit adaptation of Chen et al., Figures 6(b) and 7.
// Configure a burst with start/frame_count; four natural-order samples per beat.
// Global ce pauses ALL pipeline state on input gaps. After the final input,
// synthetic tokens flush the pipeline; only requested outputs reach the port.
module paper_fft_top #(parameter N=1024, WINDOW=0)(
 input clk,rst_n,start, input [15:0] frame_count,
 input valid_in, input [31:0] din0,din1,din2,din3,
 output ready_in, output reg busy,done,
 output valid_out, output [31:0] dout0,dout1,dout2,dout3,
 output [15:0] output_frame, output [$clog2(N)-1:0] output_bin,
 output output_last);
localparam L=N/4, LW=$clog2(L), STAGES=$clog2(L);
wire launch=start && !busy;
wire clear=!rst_n || launch;
reg [31:0] total_beats, fed, collected, emitted;
assign ready_in=busy && fed<total_beats;
wire ce=busy && (!ready_in || valid_in);
wire [31:0] input_data[0:3];
assign input_data[0]=ready_in ? din0:0;
assign input_data[1]=ready_in ? din1:0;
assign input_data[2]=ready_in ? din2:0;
assign input_data[3]=ready_in ? din3:0;
reg [15:0] window_rom[0:N-1];
initial $readmemh("window_posit.mem",window_rom);
wire [31:0] lane[0:3];
wire [3:0] lane_valid;
genvar r,s;
generate for(r=0;r<4;r=r+1) begin: LANE
 wire [31:0] data[0:STAGES];
 wire [STAGES:0] v;
 assign data[0]=input_data[r];
 assign v[0]=busy;
 for(s=0;s<STAGES;s=s+1) begin: STAGE
  paper_sdf_stage #(.L(L),.STAGE(s),.DEPTH(L>>(s+1))) u(
   .clk(clk),.clear(clear),.ce(ce),.valid_in(v[s]),.din(data[s]),
   .window_coeff(WINDOW ? window_rom[(fed%L)*4+r] : 16'h4000),
   .dout(data[s+1]),.valid_out(v[s+1]));
 end
 assign lane[r]=data[STAGES];
 assign lane_valid[r]=v[STAGES];
end endgenerate

// SDF bins arrive bit-reversed. Rotate using their actual bin number, combine
// the four lanes, then reorder once in the output data RAM.
reg [LW-1:0] lane_index;
wire [LW-1:0] k;
generate for(s=0;s<LW;s=s+1) begin: REVERSE
 assign k[s]=lane_index[LW-1-s];
end endgenerate
reg [31:0] tw[0:1023];
initial $readmemh("twiddle_posit.mem",tw);
wire [31:0] cross_product[0:3];
reg [31:0] cross_reg[0:3];
reg cross_valid, bf_valid, final_valid;
reg [LW-1:0] cross_k,bf_k,final_k;
generate for(r=0;r<4;r=r+1) begin: CROSS
 paper_cmul u(lane[r],tw[(r*k*(1024/N))%1024],cross_product[r]);
end endgenerate
wire [31:0] b0,b1,b2,b3;
reg [31:0] br0,br1,br2,br3;
paper_bf bf0(cross_reg[0],cross_reg[2],b0,b1);
paper_bf bf1(cross_reg[1],cross_reg[3],b2,b3);
wire [31:0] f0,f1,f2,f3;
reg [31:0] fr0,fr1,fr2,fr3;
wire unused_valid;
MDF_stage9 last_bf(clk,rst_n,br0,br1,br2,br3,bf_valid,f0,f1,f2,f3,unused_valid);
integer i;
always @(posedge clk) begin
 if(clear) begin
  lane_index<=0; collected<=0; cross_valid<=0; bf_valid<=0; final_valid<=0;
  cross_k<=0; bf_k<=0; final_k<=0;
  for(i=0;i<4;i=i+1) cross_reg[i]<=0;
  br0<=0; br1<=0; br2<=0; br3<=0;
  fr0<=0; fr1<=0; fr2<=0; fr3<=0;
 end else if(ce) begin
  cross_valid<=(&lane_valid) && collected<total_beats;
  if((&lane_valid) && collected<total_beats) begin
   collected<=collected+1;
   lane_index<=lane_index+1'b1; cross_k<=k;
   for(i=0;i<4;i=i+1) cross_reg[i]<=cross_product[i];
  end
  bf_valid<=cross_valid;
  if(cross_valid) begin
   bf_k<=cross_k; br0<=b0; br1<=b1; br2<=b2; br3<=b3;
  end
  final_valid<=bf_valid;
  if(bf_valid) begin
   final_k<=bf_k; fr0<=f0; fr1<=f1; fr2<=f2; fr3<=f3;
  end
 end
end

// Two frame banks permit writes of the next frame while reading this frame.
// Asynchronous multi-read RTL: FPGA BRAM mapping is not asserted by this model.
reg [31:0] output_ram[0:2*N-1];
reg write_bank,read_bank,reading;
reg [LW-1:0] write_count,read_count;
wire [31:0] read_base=read_bank*N+read_count*4;
assign dout0=output_ram[read_base];
assign dout1=output_ram[read_base+1];
assign dout2=output_ram[read_base+2];
assign dout3=output_ram[read_base+3];
assign valid_out=ce && reading && emitted<total_beats;
assign output_frame=emitted/L;
assign output_bin=read_count*4;
assign output_last=valid_out && emitted==total_beats-1;
always @(posedge clk) begin
 if(clear) begin
  write_bank<=0; read_bank<=0; reading<=0;
  write_count<=0; read_count<=0; emitted<=0;
 end else if(ce) begin
  if(final_valid) begin
   output_ram[write_bank*N+final_k]<=fr0;
   output_ram[write_bank*N+final_k+L]<=fr1;
   output_ram[write_bank*N+final_k+2*L]<=fr2;
   output_ram[write_bank*N+final_k+3*L]<=fr3;
   write_count<=write_count+1'b1;
   if(write_count==L-1) begin write_bank<=!write_bank; reading<=1; end
  end
  if(valid_out) begin
   emitted<=emitted+1; read_count<=read_count+1'b1;
   if(read_count==L-1) read_bank<=!read_bank;
  end
 end
end
always @(posedge clk) begin
 if(!rst_n) begin busy<=0; done<=0; fed<=0; total_beats<=0; end
 else begin
  done<=0;
  if(launch) begin
   busy<=frame_count!=0; total_beats<=frame_count*L; fed<=0;
   if(frame_count==0) done<=1;
  end else if(busy) begin
   if(ready_in && valid_in) fed<=fed+1;
   if(output_last) begin busy<=0; done<=1; end
  end
 end
end
endmodule
