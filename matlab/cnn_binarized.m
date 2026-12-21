disp('--- Starting Software Training Phase ---');
[XTrain, YTrain] = digitTrain4DArrayData;
layers = [
    imageInputLayer([28 28 1], 'Normalization', 'none') 
    convolution2dLayer(3, 8, 'Padding', 'same')
    reluLayer
    maxPooling2dLayer(2, 'Stride', 2)
    fullyConnectedLayer(10)
    softmaxLayer
    classificationLayer
];
options = trainingOptions('sgdm', 'MaxEpochs', 15, 'Plots', 'training-progress');
myNet = trainNetwork(XTrain, YTrain, layers, options);
disp('--- Extracting Learned Weights for Hardware ROM ---');
W_conv = squeeze(myNet.Layers(2).Weights); 
B_conv = squeeze(myNet.Layers(2).Bias);
W_fc = myNet.Layers(5).Weights;
B_fc = myNet.Layers(5).Bias;
disp('Please select the image file to analyze...');
[fileName, folderPath] = uigetfile({'*.png;*.jpg;*.jpeg', 'Image Files'}, 'Select your image');
if isequal(fileName, 0)
    disp('You canceled the file selection.');
else
    fullFilePath = fullfile(folderPath, fileName);
    myImage = imread(fullFilePath);
    if size(myImage, 3) == 3
        myImage = rgb2gray(myImage);
    end
    myImage = imresize(myImage, [28 28]);
    myImage = imbinarize(myImage); 
    
    hardware_image = double(myImage); 
    % VIVADO HARDWARE EXPORT: Save the 28x28 image to a Hex file
    disp('--- Exporting Image for Vivado Simulation ---');
    export_img = uint8(hardware_image);
    flattened_img = reshape(export_img', 1, []); 
    
    fileID = fopen('test_image.hex', 'w');
    for i = 1:length(flattened_img)
        fprintf(fileID, '%02X\n', flattened_img(i)); 
    end
    fclose(fileID);
    disp('SUCCESS: test_image.hex has been generated in your current folder!');
    % VIVADO HARDWARE EXPORT: Save Weights and Biases to Hex Files
    disp('--- Exporting Learned Weights for Vivado ---');
    % 1. Convert floating-point decimals to 8-bit signed integers (-128 to 127)
    W_fc_hw = int8(W_fc * 127);
    B_fc_hw = int8(B_fc * 127);
    % 2. Export Fully Connected Weights (FIXED SCRAMBLING)
    % Unflatten the 1568 weights back into their [Classes, Y, X, Channels] grid
    W_fc_3D = reshape(W_fc_hw, [10, 14, 14, 8]); 
    % Swap Y and X to match Verilog's Row-Major addressing
    W_fc_permuted = permute(W_fc_3D, [1, 3, 2, 4]); 
    % Reflatten back into a 2D matrix
    W_fc_fixed = reshape(W_fc_permuted, [10, 1568]); 
    % Transpose and prepare for hex export
    flat_W_fc = reshape(W_fc_fixed', 1, []);
    fileID = fopen('fc_weights.hex', 'w');
    for i = 1:length(flat_W_fc)
        % typecast converts negative numbers into proper 2s complement Hex
        fprintf(fileID, '%02X\n', typecast(flat_W_fc(i), 'uint8')); 
    end
    fclose(fileID);
    % VIVADO HARDWARE EXPORT: Save Convolution Weights & Biases
    disp('--- Exporting Convolution Weights for Vivado ---');
    % 1. Convert floating-point decimals to 8-bit signed integers (-128 to 127)
    W_conv_hw = int8(W_conv * 127);
    B_conv_hw = int8(B_conv * 127);
    % 2. Export Convolution Weights (3x3x8 = 72 numbers)
    % We flatten the 3D array into a 1D list for the BRAM
    W_conv_row_major = permute(W_conv_hw, [2, 1, 3]);
    flat_W_conv = reshape(W_conv_row_major, 1, []); 
    fileID = fopen('conv_weights.hex', 'w');
    for i = 1:length(flat_W_conv)
        % typecast converts negative numbers into proper 2s complement Hex
        fprintf(fileID, '%02X\n', typecast(flat_W_conv(i), 'uint8')); 
    end
    fclose(fileID);
    % 3. Export Convolution Biases (8 numbers)
    fileID = fopen('conv_biases.hex', 'w');
    for i = 1:length(B_conv_hw)
        fprintf(fileID, '%02X\n', typecast(B_conv_hw(i), 'uint8'));
    end
    fclose(fileID);
    disp('SUCCESS: conv_weights.hex and conv_biases.hex generated!');
    % 3. Export Fully Connected Biases (10 numbers)
    fileID = fopen('fc_biases.hex', 'w');
    for i = 1:length(B_fc_hw)
        fprintf(fileID, '%02X\n', typecast(B_fc_hw(i), 'uint8'));
    end
    fclose(fileID);
    disp('SUCCESS: fc_weights.hex and fc_biases.hex generated!');
    disp('--- Starting Hardware Clock Cycles ---');
    disp('Processing Layer 2: Convolution (MAC Units)...');
    out_conv = custom_convolution_8ch( ...
    hardware_image, ...
    double(W_conv_hw)/127, ...
    double(B_conv_hw)/127);
    
    disp('Processing Layer 3: ReLU (Logic Comparators)...');
    out_relu = custom_relu(out_conv);
    
    disp('Processing Layer 4: Max Pooling (Downsamplers)...');
    out_pool = custom_maxpool(out_relu);
    
    disp('Processing Routing: Flattening 3D memory to 1D Bus...');
    out_flat = custom_flatten(out_pool);
    
    disp('Processing Layer 5: Fully Connected (Matrix Multipliers)...');
    out_fc = custom_fully_connected( ...
    out_flat, ...
    double(W_fc_hw)/127, ...
    double(B_fc_hw)/127);
    disp('FC Scores:')
    disp(out_fc)
    
    disp('Processing Layer 6: Softmax (LUT Exponential Approximation)...');
    out_soft = custom_softmax(out_fc);
    
    disp('Processing Layer 7: Classification (Max Index Finder)...');
    final_prediction = custom_classification(out_soft);
    
    figure; 
    imshow(myImage);
    
    predicted_digit = final_prediction - 1; 
    
    title(['Custom Hardware Says: ', num2str(predicted_digit)]);
    disp('=========================================');
    disp(['THE PREDICTED DIGIT IS: ', num2str(predicted_digit)]);
    disp('=========================================');
end
% --- HELPER FUNCTIONS ---
function Output = custom_convolution_8ch(Image, Weights, Biases)
    padded_img = zeros(30, 30);
    padded_img(2:29, 2:29) = Image;
    Output = zeros(28, 28, 8); 
    for filter_idx = 1:8
        for y = 1:28
            for x = 1:28
                accumulator = 0; 
                for fy = 1:3
                    for fx = 1:3
                        pixel = padded_img(y + fy - 1, x + fx - 1);
                        weight = Weights(fy, fx, filter_idx);
                        accumulator = accumulator + (pixel * weight);
                    end
                end
                Output(y, x, filter_idx) = accumulator + Biases(filter_idx);
            end
        end
    end
end
function Output = custom_relu(Input)
    [rows, cols, channels] = size(Input);
    Output = zeros(rows, cols, channels);
    for c = 1:channels
        for y = 1:rows
            for x = 1:cols
                if Input(y, x, c) < 0
                    Output(y, x, c) = 0;
                else
                    Output(y, x, c) = Input(y, x, c);
                end
            end
        end
    end
end
function Output = custom_maxpool(Input)
    [rows, cols, channels] = size(Input);
    out_rows = floor(rows / 2);
    out_cols = floor(cols / 2);
    Output = zeros(out_rows, out_cols, channels);
    for c = 1:channels
        for y = 1:out_rows
            for x = 1:out_cols
                sy = (y - 1) * 2 + 1;
                sx = (x - 1) * 2 + 1;
                p1 = Input(sy, sx, c);
                p2 = Input(sy, sx+1, c);
                p3 = Input(sy+1, sx, c);
                p4 = Input(sy+1, sx+1, c);
                biggest = p1;
                if p2 > biggest; biggest = p2; end
                if p3 > biggest; biggest = p3; end
                if p4 > biggest; biggest = p4; end
                Output(y, x, c) = biggest;
            end
        end
    end
end
function Output = custom_flatten(Input)
    [rows, cols, channels] = size(Input);
    Output = zeros(rows * cols * channels, 1);
    index = 1;
    for c = 1:channels
        for x = 1:cols
            for y = 1:rows
                Output(index) = Input(y, x, c);
                index = index + 1;
            end
        end
    end
end
function Output = custom_fully_connected(Input, Weights, Biases)
    [num_classes, num_inputs] = size(Weights);
    Output = zeros(num_classes, 1);
    for c = 1:num_classes
        accumulator = 0;
        for i = 1:num_inputs
            accumulator = accumulator + (Input(i) * Weights(c, i));
        end
        Output(c) = accumulator + Biases(c);
    end
end
function Output = custom_softmax(Input)
    num_classes = length(Input);
    Output = zeros(num_classes, 1);
    sum_exp = 0;
    max_val = max(Input); 
    for c = 1:num_classes
        Output(c) = exp(Input(c) - max_val);
        sum_exp = sum_exp + Output(c);
    end
    for c = 1:num_classes
        Output(c) = Output(c) / sum_exp;
    end
end
function winning_index = custom_classification(Percentages)
    num_classes = length(Percentages);
    highest_percent = Percentages(1);
    winning_index = 1; 
    for c = 2:num_classes
        if Percentages(c) > highest_percent
            highest_percent = Percentages(c);
            winning_index = c;
        end
    end
end