`timescale 1ns/1ps
// First SDF stage. Pause just as the stage enters its compute phase.
module controller_tb;
  reg clk=0, rst_n=0, valid_in=0;
  wire valid_out, done;
  integer count=0, frame;
  sdf_controller dut(.clk(clk), .rst_n(rst_n), .valid_in(valid_in),
                     .valid_out(valid_out), .done(done));
  always #5 clk=~clk;
  always @(posedge clk) if(valid_out) count=count+1;
  initial begin
    repeat(3) @(negedge clk);
    rst_n=1;
    for(frame=0;frame<2;frame=frame+1) begin
      count=0;
      valid_in=1;
      repeat(128) @(negedge clk);
      valid_in=0;
      repeat(3) begin
        @(negedge clk);
        if(valid_out!==0 || count!=0) $fatal(1,"Spurious output during gap");
      end
      valid_in=1;
      repeat(128) @(negedge clk);
      valid_in=0;
      repeat(140) @(negedge clk);
      if(count!=256 || done!==0) $fatal(1,"Frame %0d valid count %0d",frame,count);
    end
    $display("PASS two frames, paused compute phase and restart");
    $finish;
  end
endmodule
