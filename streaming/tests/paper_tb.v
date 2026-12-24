`timescale 1ns/1ps
module paper_tb;
parameter N=1024, WINDOW=0;
localparam FRAMES=4, BEATS=FRAMES*N/4;
reg clk=0,rst_n=0,start=0,valid_in=0;
wire ready_in,busy,done,valid_out,last;
reg [31:0] d0=0,d1=0,d2=0,d3=0;
wire [31:0] q0,q1,q2,q3;
wire [15:0] frame;
wire [$clog2(N)-1:0] bin;
paper_fft_top #(.N(N),.WINDOW(WINDOW)) dut(
 .clk(clk),.rst_n(rst_n),.start(start),.frame_count(16'd4),
 .valid_in(valid_in),.din0(d0),.din1(d1),.din2(d2),.din3(d3),
 .ready_in(ready_in),.busy(busy),.done(done),.valid_out(valid_out),
 .dout0(q0),.dout1(q1),.dout2(q2),.dout3(q3),
 .output_frame(frame),.output_bin(bin),.output_last(last));
always #5 clk=~clk;
reg [31:0] samples[0:FRAMES*N-1];
integer pass,i,fd,count=0,overlap=0,ticks=0;
initial begin
 $readmemh("inputs.mem",samples);
 repeat(3) @(negedge clk); rst_n=1;
 for(pass=0;pass<2;pass=pass+1) begin
  count=0; overlap=0; ticks=0;
  if(pass==0) fd=$fopen("actual0.hex","w");
  else fd=$fopen("actual1.hex","w");
  @(negedge clk); start=1;
  @(negedge clk); start=0;
  for(i=0;i<BEATS;i=i+1) begin
   if(!ready_in) $fatal(1,"Unexpected input stall between frames");
   if(pass==1 && i%11==3) begin
    valid_in=0; repeat(2) @(negedge clk);
   end
   valid_in=1;
   d0=samples[4*i]; d1=samples[4*i+1];
   d2=samples[4*i+2]; d3=samples[4*i+3];
   @(negedge clk);
  end
  valid_in=0;
  wait(done); @(negedge clk);
  if(count!=FRAMES*N) $fatal(1,"Wrong count %0d",count);
  if(overlap==0) $fatal(1,"No concurrent input/output occurred");
  $display("PASS burst %0d: %0d samples, %0d overlapping I/O beats, %0d cycles",pass,count,overlap,ticks);
  $fclose(fd);
  repeat(5) @(negedge clk);
 end
 $display("PASS continuous frames, gaps, restart without reset, natural output order metadata");
 $finish;
end
always @(posedge clk) begin
 if(busy) ticks=ticks+1;
 if(valid_out) begin
  if((^{q0,q1,q2,q3})===1'bx) $fatal(1,"Unknown output");
  if(frame!=count/N || bin!=count%N) $fatal(1,"Output metadata mismatch");
  if(last!=(count==FRAMES*N-4)) $fatal(1,"Incorrect last flag");
  $fdisplay(fd,"%08h\n%08h\n%08h\n%08h",q0,q1,q2,q3);
  count=count+4;
  if(count%N==0) begin
   $fflush(fd); $display("Burst %0d frame %0d/4 complete",pass,count/N);
  end
  if(ready_in && valid_in) overlap=overlap+1;
 end
end
initial begin #1000000; $fatal(1,"Watchdog timeout"); end
endmodule
