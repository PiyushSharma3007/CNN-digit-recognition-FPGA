# Handwritten Digit Recognition Using CNN & Verilog HDL

A 7-layer Convolutional Neural Network (CNN) for recognizing handwritten digits (`0–9`) from `28 × 28` grayscale images. The model is trained, INT8-quantized, and golden-verified in **MATLAB**, then implemented as a register-transfer-level (RTL) hardware pipeline in **Verilog HDL** and functionally verified in **Xilinx Vivado**, targeting an **AMD Spartan-7 FPGA**.

---

## Project Team

* **Authors:** Piyush Sharma (1024220014), Aviral (1024220002)
* **Mentor:** Prof. Sujit Kumar Patel
* **Institution:** Thapar Institute of Engineering and Technology, Patiala

---

## Repository Structure

```text
cnn-digit-recognition-fpga/
├── matlab/
│   ├── cnn_grayscale.m       # Final grayscale pipeline (0-255 pixels, /255 golden model)
│   └── cnn_binarized.m       # Binarized pipeline (imbinarize 0/1 pixels)
├── rtl/
│   ├── top_module.v          # Top-level integration, memories, buffers & handshaking
│   ├── convolution_layer.v   # 3x3 8-channel MAC + shift rescaling + ReLU + [0,255] clamp
│   ├── maxpool_layer.v       # 2x2 stride-2 max pooling via combinational comparator tree
│   ├── buffer_module.v       # 8 KB (8192 x 8-bit) inter-layer RAM buffer
│   ├── fully_connected_layer.v # Sequential MAC engine (1,568 -> 10 neurons)
│   └── classification_layer.v  # 10-class signed 32-bit argmax comparator
├── sim/
│   └── testbench.v           # 50 MHz self-checking testbench & scoreboard dump
├── hex/                      # Pre-generated INT8 2's complement .hex ROM/image files
├── samples/                  # Sample handwritten digit input images (Digit 4 & Digit 7)
├── docs/                     # Vivado waveforms, Tcl console logs & MATLAB outputs
├── .gitignore                # Excludes Vivado build artifacts & temporary files
└── README.md
```

---

## Architecture Overview

| Stage | Layer | Input Shape | Output Shape | Hardware Implementation |
| :--- | :--- | :--- | :--- | :--- |
| **1** | Input Image | `28 × 28 × 1` | `28 × 28 × 1` | `image_input_bram [0:783]` (8-bit unsigned) |
| **2** | Convolution + ReLU | `28 × 28 × 1` | `28 × 28 × 8` | FSM `3 × 3` MAC, zero-padding, `>>> 8` / `+ bias` / `>>> 7` rescaling, ReLU & `[0, 255]` clamp |
| **3** | Inter-Layer Buffer 1 | `28 × 28 × 8` | `28 × 28 × 8` | `buffer_module` (`8192 × 8-bit` RAM) |
| **4** | Max Pooling | `28 × 28 × 8` | `14 × 14 × 8` | `2 × 2` stride-2 combinational comparator tree |
| **5** | Inter-Layer Buffer 2 | `14 × 14 × 8` | `1,568 × 1` | `buffer_module` (`8192 × 8-bit` RAM, flattened) |
| **6** | Fully Connected | `1,568 × 1` | `10 × 1` | Sequential MAC across `15,680` INT8 weights + 10 biases (`32-bit` signed accumulator) |
| **7** | Classification | `10 × 1` | `4-bit` digit (`0–9`) | Signed 32-bit argmax comparator (replaces exponential Softmax in hardware) |

---

## Key Engineering Highlights

* **Signed INT8 Quantization & 2's Complement Export:** All trained floating-point weights and biases are quantized (`int8(W * 127)`) and exported as 2's complement `.hex` files (`conv_weights.hex`, `conv_biases.hex`, `fc_weights.hex`, `fc_biases.hex`, and `test_image.hex`) via `typecast(..., 'uint8')`.
* **Column-Major to Row-Major Permutation:** MATLAB stores matrices in column-major order, whereas Verilog BRAM/ROM addressing is row-major. Both `W_conv` and `W_fc` are explicitly permuted during export so hardware addresses align cleanly.
* **Resource-Efficient Classification:** Instead of synthesizing a costly exponential `exp()` Softmax circuit on the FPGA, `classification_layer.v` computes the argmax directly over the 32-bit signed FC scores, guaranteeing the exact same winning digit prediction.
* **Edge-Triggered Stage Handshaking:** `top_module.v` connects all layers using reset-aware done pulses (including `conv_done_pulse`) and inter-layer RAM buffers.

---

## Verification Results (MATLAB vs. Vivado @ 50 MHz)

Functional simulation was verified at **50 MHz** (`20 ns` clock period) in Xilinx Vivado, matching the custom MATLAB golden model across both grayscale and binarized test modes.

### Grayscale Mode (Without Binarization) — Predicted Digit: `4`

| Digit | MATLAB FC Score (Float) | Verilog RTL Score (`score_bank`) |
| :---: | :---: | :---: |
| 0 | `-1.4300` | `-28` |
| 1 | `0.7988` | `-261` |
| 2 | `-0.4402` | `-198` |
| 3 | `-0.7829` | `-125` |
| **4** | **`3.1386`** | **`686`** |
| 5 | `0.5856` | `35` |
| 6 | `1.5991` | `246` |
| 7 | `-3.4881` | `-647` |
| 8 | `0.4369` | `200` |
| 9 | `-0.1782` | `103` |

### Binarized Mode (With Binarization) — Predicted Digit: `7`

| Digit | MATLAB FC Score (Float) | Verilog RTL Score (`score_bank`) |
| :---: | :---: | :---: |
| 0 | `-0.9147` | `-15` |
| 1 | `0.8421` | `-238` |
| 2 | `2.4524` | `-9` |
| 3 | `1.8332` | `131` |
| 4 | `-2.8810` | `77` |
| 5 | `-0.2666` | `-22` |
| 6 | `-6.6165` | `-599` |
| **7** | **`5.6564`** | **`330`** |
| 8 | `-0.9486` | `54` |
| 9 | `-0.1237` | `94` |

*Total RTL simulation runtime: `~4.71 ms` (`4,714,400 ns`) at `50 MHz`.*

---

## How to Run

### Step 1: MATLAB Training & Hex Export *(Optional)*
> **Note:** Pre-generated `.hex` files are already included in `hex/`, so you can skip straight to **Step 2** if you only want to run the Vivado RTL simulation.

1. Open `matlab/cnn_grayscale.m` (or `matlab/cnn_binarized.m`) in MATLAB.
2. Run the script to train the 7-layer CNN (`digitTrain4DArrayData`, SGDM, 15 epochs).
3. Select a handwritten digit image (`.png`, `.jpg`, or `.jpeg`) when prompted.
4. The script prints the MATLAB golden-model prediction and generates all five `.hex` files in the working folder.

### Step 2: Xilinx Vivado Simulation
1. Create a new RTL project in **Xilinx Vivado** targeting an **AMD Spartan-7 FPGA**.
2. Add all files in `rtl/` as **Design Sources**.
3. Add `sim/testbench.v` and the five `.hex` files from `hex/` as **Simulation Sources**.
4. Set `testbench` as the simulation top module and click **Run Behavioral Simulation**.
5. Inspect `final_prediction[3:0]`, `system_finished`, and the Tcl Console scoreboard output.

---

## Tools & Technologies

* **Software & Training:** MATLAB (Deep Learning Toolbox)
* **Hardware Description:** Verilog HDL (RTL)
* **Simulation & Verification:** Xilinx Vivado (Behavioral Simulation)
* **Target Device:** AMD Spartan-7 FPGA
