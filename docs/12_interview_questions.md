# 12. Questions you must be able to answer

Answer each one **out loud, without notes**, in two or three sentences. If you can't, the chapter number tells you where to look. I will ask you these and push back on your answers, the way an interviewer would.

## Basics (chapter 1)
1. What is the difference between a LUT, a flip-flop, a BRAM and a DSP slice?
2. Why do we use `<=` inside `always @(posedge clk)`? What goes wrong with `=`?
3. What is the critical path? How does pipelining change Fmax, latency and throughput?
4. What is setup time? What does negative slack mean?

## System (chapter 2)
5. Why one clock with a clock enable instead of a separate 25 MHz clock?
6. Explain valid/ready. When exactly does a pixel move? What is back-pressure?
7. Why two frame buffers? Why dual-port?
8. Why 320×240 and not 640×480?

## UART (chapter 3)
9. Why sample in the middle of each bit? How many clock cycles is one bit at 115,200 baud?
10. What is metastability, and what does a 2-flip-flop synchronizer do about it? Which signals in this design need one?
11. Why the `A5 5A` header? What happens if the cable is pulled out halfway through an image?

## Grayscale and memory (chapter 4)
12. Derive 77, 150 and 29. Why is it good that they add up to 256?
13. What makes Vivado use BRAM instead of flip-flops? What happens if you read asynchronously?
14. Why does `frame_reader` need a FIFO? What would break without it?

## Convolution (chapter 5) — expect the most questions here
15. Draw the line buffers and the window. What is stored where, after pixel (r, c) arrives?
16. Why is the output delayed by W + 1 pixels? What is draining?
17. How do you handle the image borders? What would appear at the left edge without the mask?
18. Why is the accumulator 21 bits? Why `{1'b0, pixel}` before multiplying?
19. Why LUTRAM for the line buffers and not BRAM? What would change if you used BRAM?
20. Correlation vs convolution: which one did you implement and does it matter for Sobel?

## The comparison (chapter 6)
21. Draw both MAC datapaths. Where is the critical path in each?
22. Why is latency almost the same for both, but throughput 9× different?
23. Why can the parallel version have a *higher* Fmax despite 9× the multipliers?
24. When would you choose the sequential version? Give a real-world example.
25. What would a 3-multiplier version look like? Its throughput and DSP count?
26. Why do 8×8 multipliers sometimes end up in LUTs, and how did you control that?

## Histogram, FSM, VGA (chapters 7–9)
27. Why does histogram equalization need two passes?
28. Explain the read-modify-write hazard in histogram counting and two ways to solve it.
29. How did you avoid a divider in the equalization?
30. Draw your FSM. Why freeze the switch settings in START? Is it Moore or Mealy?
31. Why does the alert only apply to edge filters?
32. Give the 640×480 VGA timing numbers. Why must hsync and vsync be delayed through the display pipeline?
33. How does the palette make 256 colours from 16?

## Verification (chapter 10)
34. What is a golden model and why must it be bit-exact, not "close"?
35. Why test with random stalls?
36. Tell me about a bug you found and how you found it.
