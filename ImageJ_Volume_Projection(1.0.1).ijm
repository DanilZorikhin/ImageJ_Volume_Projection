// ==========================================
// МЕГА-СКРИПТ: ImageJ Volume Projection (v1.0.1)
// ==========================================

// Загружаем последние использованные пути (если их нет, берем C:\)
lastInput = call("ij.Prefs.get", "volume_project.input_dir", "C:\\");
lastOutput = call("ij.Prefs.get", "volume_project.output_dir", "C:\\");

// --- ШАГ 1: Диалоговое окно настроек ---
Dialog.create("Processing Settings");

Dialog.addDirectory("Input Folder (TIFFs):", lastInput);
Dialog.addDirectory("Output Folder (Results):", lastOutput);

Dialog.addCheckbox("Save processed stack", false); 

Dialog.addChoice("Projection type:", newArray("XZ", "YZ"), "XZ");

Dialog.addNumber("Z-aspect:", 5.0); 
Dialog.addNumber("Scale:", 1.0);

Dialog.addCheckbox("structures detector", false);

Dialog.addNumber("Structure Threshold (0-255):", 30);
Dialog.addNumber("Min Structure Size (px):", 200);
Dialog.addNumber("Width Filter (% of scan width):", 50);
Dialog.addNumber("Edge Y-Margin (% top/bottom):", 15);

Dialog.addHelp("https://github.com/DanilZorikhin/ImageJ_Volume_Projection/blob/main/README.md");

Dialog.show();

// --- ШАГ 2: Считываем значения из окна ---

inputDir = Dialog.getString();
outputDir = Dialog.getString();

saveStack = Dialog.getCheckbox(); 

projectionType = Dialog.getChoice();
 
targetZaspect = Dialog.getNumber();     
vvScale = Dialog.getNumber();     

doStructures = Dialog.getCheckbox(); 
      
structThreshold = Dialog.getNumber();   
minStructSize = Dialog.getNumber();     
widthFilterPct = Dialog.getNumber();    
heightMarginPct = Dialog.getNumber();

if (inputDir == "" || outputDir == "") {
    exit("Cancelled: Folder paths are empty.");
}

// СОХРАНЯЕМ новые пути в настройки для следующего запуска
call("ij.Prefs.set", "volume_project.input_dir", inputDir);
call("ij.Prefs.set", "volume_project.output_dir", outputDir);

// Составляем список tiff файлов в выбранной папке
list = getFileList(inputDir);
tiffList = newArray(0);
for (i = 0; i < list.length; i++) {
	fileName = list[i];
	lowerName = toLowerCase(fileName);
	if (!File.isDirectory(inputDir + fileName) && (endsWith(lowerName, ".tif") || endsWith(lowerName, ".tiff"))) {
		tiffList = Array.concat(tiffList, fileName);
	}
}

if (tiffList.length == 0 ) {
	exit("Error: No TIFF files found in the selected folder");
}

setBatchMode(true); 


// Переводим проценты в доли
widthFilter = widthFilterPct / 100.0;
heightMargin = heightMarginPct / 100.0;

// Константа (порог для определения рамки скана)
frameThreshold = 100; 

// Настройки углов и суффиксов
if (projectionType == "XZ") {
    vvAngles = "angle_x=270 angle_y=0 angle_z=0";
    fileSuffix = "_XZ";
} else {
    vvAngles = "angle_x=270 angle_y=90 angle_z=0"; 
    fileSuffix = "_YZ";
}

// --- ШАГ 3: Основной цикл ---
for (i = 0; i < tiffList.length; i++) {

    originalName = tiffList[i];
    print("Processing: " + originalName + " (" + projectionType + ")"); 
	lowerName = toLowerCase(originalName);
    baseName = originalName;
    if (endsWith(lowerName, ".tiff")) {
        baseName = substring(originalName, 0, lengthOf(originalName) - 5);
    } else if (endsWith(lowerName, ".tif")) {
        baseName = substring(originalName, 0, lengthOf(originalName) - 4);
    }
    
    sampleDir = outputDir + baseName + File.separator;
    File.makeDirectory(sampleDir);
    
    // --- ЧАСТЬ 1: Контраст и Volume Viewer ---
    open(inputDir + originalName);
    id_before = getImageID();
    run("Enhance Contrast...", "saturated=0.35 use");
    
    if (saveStack == 1) {
        saveAs("Tiff", sampleDir + originalName);
    }
    
    vvParams = "display_mode=4 interpolation=2 bg_r=0 bg_g=0 bg_b=0 axes=1 " +
               "useLight=1 lightRed=0 lightGreen=255 lightBlue=0 ambientValue=1 diffuseValue=0 specularValue=0 shineValue=0 objectLightValue=0 " +
               vvAngles + " snapshot=1 " +
               "width=1200 height=900 " +
               "z-aspect=" + targetZaspect + " scale=" + vvScale;
    
    run("Volume Viewer", vvParams);
    
    snapshotID = getImageID();
    
    if (snapshotID == id_before) {
        print("!!! Error: Volume Viewer didn't create a snapshot. File skipped.");
        close(originalName);
        continue; 
    }
    
    saveAs("Tiff", sampleDir + baseName + fileSuffix + ".tif");
    
    // --- ЧАСТЬ 2: Анализ структур ---
    if (doStructures) {
        run("Clear Results"); 

		selectImage(snapshotID);
        run("Duplicate...", "title=Color_Temp");
        run("Split Channels");
        
        // 2.1. Поиск рамки и ее координат (Y и H нужны для отступов)

        selectWindow("Color_Temp (blue)");
        
        setThreshold(frameThreshold, 255); 
        run("Convert to Mask");
        run("Analyze Particles...", "size=500-Infinity pixel show=Nothing");
        close("Color_Temp (blue)");
        
        if (nResults > 0) {
        	frameW = 0; 
        	maxArea = 0;	
	        for (j = 0; j < nResults; j++) {
            	a = getResult("Area", j);
            	if (a > maxArea) {
                	maxArea = a;
               		frameW = getResult("Width", j);
                	frameY = getResult("BY", j);     // Запоминаем Y-координату рамки
               		frameH = getResult("Height", j); // Запоминаем высоту рамки
            	}
        	}
        	
        } else {
        	frameW = getWidth() / 2;
        	frameY = 0;
        	frameH = getHeight();
        }

        
        // Вычисляем зону поиска с отступами
        marginPx = frameH * heightMargin;
        yTopLimit = frameY + marginPx;
        yBottomLimit = frameY + frameH - marginPx;
        print("Y-search zone: from " + yTopLimit + " to " + yBottomLimit);
        
        // 2.2. Вычитание красного канала из зеленого
        
        selectWindow("Color_Temp (green)");
        greenID = getImageID();
        selectWindow("Color_Temp (red)");
        redID = getImageID();
        
        imageCalculator("Subtract create 8-bit", greenID, redID);
        
        resultID = getImageID();
        
        close("Color_Temp (red)");
        close("Color_Temp (green)");
        
        // 2.3. Поиск и фильтрация
        selectImage(resultID);
        run("Enhance Contrast...", "saturated=0.5");
        setThreshold(structThreshold, 255); 
        run("Convert to Mask");
        
        run("Set Measurements...", "area bounding decimal=2");
        run("Clear Results"); 
        run("Analyze Particles...", "size=" + minStructSize + "-Infinity pixel show=Nothing");

		selectImage(resultID);
		close();
        
        // 2.4. Сбор данных (Ширина + Отступ по высоте)
        validX = newArray(0);
        validY = newArray(0);
        validW = newArray(0);
        validH = newArray(0);
        
        for (j = 0; j < nResults; j++) {
            tx = getResult("BX", j);
            ty = getResult("BY", j);
            tw = getResult("Width", j);
            th = getResult("Height", j);
            
            // Вычисляем центр структуры по Y
            centerY = ty + (th / 2);
            
            // Условие: ширина меньше лимита И центр находится внутри зоны с учетом отступов
            if (tw < frameW * widthFilter && centerY > yTopLimit && centerY < yBottomLimit) {
                validX = Array.concat(validX, tx);
                validY = Array.concat(validY, ty);
                validW = Array.concat(validW, tw);
                validH = Array.concat(validH, th);
            }
        }
        
        // 2.5. Сортировка
        for (j = 0; j < validX.length - 1; j++) {
            for (k = 0; k < validX.length - 1 - j; k++) {
                if (validX[k] > validX[k+1]) {
                    temp = validX[k]; validX[k] = validX[k+1]; validX[k+1] = temp;
                    temp = validY[k]; validY[k] = validY[k+1]; validY[k+1] = temp;
                    temp = validW[k]; validW[k] = validW[k+1]; validW[k+1] = temp;
                    temp = validH[k]; validH[k] = validH[k+1]; validH[k+1] = temp;
                }
            }
        }
        
        // 2.6. Сохранение ROI и CSV
        selectImage(snapshotID); 
        roiManager("Reset");
        csvData = "X,Y,Width,Height\n";
        
        for (j = 0; j < validX.length; j++) {
            makeRectangle(validX[j], validY[j], validW[j], validH[j]);
            roiManager("Add");
            csvData = csvData + validX[j] + "," + validY[j] + "," + validW[j] + "," + validH[j] + "\n";
        }
        
        if (validX.length > 0) {
            roiManager("Save", sampleDir + baseName + fileSuffix + "_Struct.zip"); 
            File.saveString(csvData, sampleDir + baseName + fileSuffix + "_Struct.csv");
            print("   -> Structures saved: " + validX.length);
        } else {
            print("   -> No structures found.");
        }
        
    }
    
    // --- ЧАСТЬ 3: Безопасная уборка ---
    
    selectImage(snapshotID);
    close();	
    
    if (isOpen(originalName)) close(originalName);
    
    if (isOpen("ROI Manager")) { 
        selectWindow("ROI Manager"); 
        run("Close"); 
    }
    
    run("Collect Garbage");
}

setBatchMode(false); 

structStatus = "No";
if (doStructures == 1) {
    structStatus = "Yes";
}

saveStatus = "No";
if (saveStack == 1) {
    saveStatus = "Yes";
}

showMessage("Done!", "Processing complete\nProjection: " + projectionType + "\nStructure detection: " + structStatus + "\nSave stack: " + saveStatus);
