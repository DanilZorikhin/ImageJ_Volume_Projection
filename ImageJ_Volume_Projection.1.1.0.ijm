// ==========================================
// МЕГА-СКРИПТ: ImageJ Volume Projection (v1.1.0)
// ==========================================
setOption("ExpandableArrays", true);
// Инициализация переменных (для окон)
inputDir = call("ij.Prefs.get", "volume_project.input_dir", "C:\\");
outputDir = call("ij.Prefs.get", "volume_project.output_dir", "C:\\");
saveStack = 0;
projectionType = "XZ";
targetZaspect = 5.0;
vvScale = 1.0;
doStructures = 0;
structThreshold = 30;
minStructSize = 200;
widthFilterPct = 50;
heightMarginPct = 15;
previewMode = 0;

// --- ЦИКЛ НАСТРОЕК И ПРЕДПРОСМОТРА ---
while (true) {
    Dialog.create("Processing Settings");
    Dialog.addDirectory("Input Folder (TIFFs):", inputDir);
    Dialog.addDirectory("Output Folder (Results):", outputDir);
    Dialog.addCheckbox("Save processed stack", saveStack);
    Dialog.addChoice("Projection type:", newArray("XZ", "YZ"), projectionType);
    Dialog.addNumber("Z-aspect:", targetZaspect);
    Dialog.addNumber("Scale:", vvScale);
    Dialog.addCheckbox("structures detector", doStructures);
    Dialog.addNumber("Structure Threshold (0-255):", structThreshold);
    Dialog.addNumber("Min Structure Size (px):", minStructSize);
    Dialog.addNumber("Width Filter (% of scan width):", widthFilterPct);
    Dialog.addNumber("Edge Y-Margin (% top/bottom):", heightMarginPct);
    Dialog.addCheckbox("Preview Mode (no save)", previewMode);
    Dialog.addHelp("https://github.com/DanilZorikhin/ImageJ_Volume_Projection/blob/main/README.md");
    Dialog.show();

    // Считываем значения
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
    previewMode = Dialog.getCheckbox();

    if (inputDir == "") exit("Cancelled: Input folder is empty.");
    
    // Сохраняем пути в настройки
    call("ij.Prefs.set", "volume_project.input_dir", inputDir);
    if (outputDir != "") call("ij.Prefs.set", "volume_project.output_dir", outputDir);

    // Получаем список файлов
    list = getFileList(inputDir);
    tiffList = newArray(0);
    for (i = 0; i < list.length; i++) {
        fileName = list[i];
        lowerName = toLowerCase(fileName);
        if (!File.isDirectory(inputDir + fileName) && (endsWith(lowerName, ".tif") || endsWith(lowerName, ".tiff"))) {
            tiffList = Array.concat(tiffList, fileName);
        }
    }

    if (tiffList.length == 0) {
        showMessage("Error", "No TIFF files found in the selected folder!\nPlease check the path.");
        continue; // Просто возвращаемся к настройкам
    }

    // Вычисляем производные параметры
    widthFilter = widthFilterPct / 100.0;
    heightMargin = heightMarginPct / 100.0;
    frameThreshold = 100; 
    
    if (projectionType == "XZ") {
        vvAngles = "angle_x=270 angle_y=0 angle_z=0";
        fileSuffix = "_XZ";
    } else {
        vvAngles = "angle_x=270 angle_y=90 angle_z=0"; 
        fileSuffix = "_YZ";
    }

    // Режим предпросмотра
    if (previewMode == 1) {

        cleanupWorkspace(); 

        setBatchMode(true); 
        processFile(tiffList[0], 0); // 0 = не сохранять
        setBatchMode(false);
        
        previewTitle = getTitle(); 
        
        if (doStructures == 1 && isOpen("ROI Manager")) {
            selectWindow("ROI Manager");
            roiManager("Show All");
            selectWindow(previewTitle); 
        }

        // Ждем закрытия окна
        showStatus("PREVIEW: Close the image window to return to settings.");
        while (isOpen(previewTitle)) {
            wait(200); 
        }
        showStatus(""); 
        cleanupWorkspace(); 
        
    } else {
        // Если кнопка предпросмотра отжата требует ввести output папку для дальнешей работы пакетной обработки
        if (outputDir == "") {
            showMessage("Error", "Please select an Output Folder to run the batch processing.");
            continue; // Возвращаемся к настройкам, чтобы пользователь выбрал папку
        }
        break; // Выходим из цикла настроек и запускаем пакет
    }
}

// --- ПАКЕТНАЯ ОБРАБОТКА ---
setBatchMode(true);
for (i = 0; i < tiffList.length; i++) {
    processFile(tiffList[i], 1); // 1 = сохранять
}
setBatchMode(false);

// Финальный отчет
structStatus = "No";
if (doStructures == 1) structStatus = "Yes";
saveStatus = "No";
if (saveStack == 1) saveStatus = "Yes";
showMessage("Done!", "Batch processing complete!\nProjection: " + projectionType + "\nStructure detection: " + structStatus + "\nSave stack: " + saveStatus);


// ==========================================
// ФУНКЦИЯ ОБРАБОТКИ ОДНОГО ФАЙЛА
// ==========================================
function processFile(originalName, saveData) {
    print("Processing: " + originalName + " (" + projectionType + ")");
    lowerName = toLowerCase(originalName);
    
    baseName = originalName;
    if (endsWith(lowerName, ".tiff")) {
        baseName = substring(originalName, 0, lengthOf(originalName) - 5);
    } else if (endsWith(lowerName, ".tif")) {
        baseName = substring(originalName, 0, lengthOf(originalName) - 4);
    }

    // Создаем папку только если это пакетный режим
    if (saveData == 1) {
        sampleDir = outputDir + baseName + File.separator;
        File.makeDirectory(sampleDir);
    }

    open(inputDir + originalName);
    id_before = getImageID();
    run("Enhance Contrast...", "saturated=0.35 use");

    if (saveData == 1 && saveStack == 1) {
        saveAs("Tiff", sampleDir + originalName);
    }

    // Volume Viewer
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
        return;
    }

    if (saveData == 1) {
        saveAs("Tiff", sampleDir + baseName + fileSuffix + ".tif");
    }

    // Анализ структур
    if (doStructures) {
        run("Set Measurements...", "area bounding decimal=2");
        run("Clear Results"); 
        selectImage(snapshotID);
        run("Duplicate...", "title=Color_Temp");
        run("Split Channels");
        
        selectWindow("Color_Temp (blue)");
        setThreshold(frameThreshold, 255); 
        run("Convert to Mask");
        run("Analyze Particles...", "size=500-Infinity pixel show=Nothing");
        close("Color_Temp (blue)");

      	// Определение размеров белой рамки как наибольшей определенной струткруы в синем канале изображения (синий канал имеет в себе только рамку)
        if (nResults > 0) {
            frameW = 0; 
            maxArea = 0;    
            for (j = 0; j < nResults; j++) {
                a = getResult("Area", j);
                if (a > maxArea) {
                    maxArea = a;
                    frameW = getResult("Width", j);
                    frameY = getResult("BY", j);     
                    frameH = getResult("Height", j); 
                }
            }
        } else {
            frameW = getWidth() / 2;
            frameY = 0;
            frameH = getHeight();
        }

		// Работа с зеленым и красными каналами изображения (вычитание из зеленого канала красного дает изображение только зеленых структур в скане)
        selectWindow("Color_Temp (green)");
        greenID = getImageID();
        selectWindow("Color_Temp (red)");
        redID = getImageID();
        imageCalculator("Subtract create 8-bit", greenID, redID);
        resultID = getImageID();
        close("Color_Temp (red)");
        close("Color_Temp (green)");

        // Определение структур и запись только тех структур, которые удовлетворяют установленным требованиям ( Width Filter, Edge Y-Margin)
        selectImage(resultID);
        run("Enhance Contrast...", "saturated=0.5");
        setThreshold(structThreshold, 255); 
        run("Convert to Mask");
        run("Clear Results"); 
        run("Analyze Particles...", "size=" + minStructSize + "-Infinity pixel show=Nothing");
        close(); 
        
        validX = newArray(0);
        validY = newArray(0);
        validW = newArray(0);
        validH = newArray(0);
        
        marginPx = frameH * heightMargin;
        yTopLimit = frameY + marginPx;
        yBottomLimit = frameY + frameH - marginPx;
        
        for (j = 0; j < nResults; j++) {
            tx = getResult("BX", j);
            ty = getResult("BY", j);
            tw = getResult("Width", j);
            th = getResult("Height", j);
            centerY = ty + (th / 2);
            
            if (tw < frameW * widthFilter && centerY > yTopLimit && centerY < yBottomLimit) {
                validX = Array.concat(validX, tx);
                validY = Array.concat(validY, ty);
                validW = Array.concat(validW, tw);
                validH = Array.concat(validH, th);
            }
        }
        // Сортировка структур в порядке слева направо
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
        
        selectImage(snapshotID); 
        roiManager("Reset");
        csvData = "X,Y,Width,Height\n";
        
        for (j = 0; j < validX.length; j++) {
            makeRectangle(validX[j], validY[j], validW[j], validH[j]);
            roiManager("Add");
            csvData = csvData + validX[j] + "," + validY[j] + "," + validW[j] + "," + validH[j] + "\n";
        }
        
        if (saveData == 1) {
            if (validX.length > 0) {
                roiManager("Save", sampleDir + baseName + fileSuffix + "_Struct.zip"); 
                File.saveString(csvData, sampleDir + baseName + fileSuffix + "_Struct.csv");
                print("   -> Structures saved: " + validX.length);
            } else {
                print("   -> No structures found.");
            }
        }
    }
    
    // Уборка
    if (saveData == 1) {
        cleanupWorkspace();
    } else {
        if (isOpen(originalName)) close(originalName);
        selectImage(snapshotID);
    }
}

// Функция очистки
function cleanupWorkspace() {
    while (nImages > 0) close();
    if (isOpen("ROI Manager")) { 
        selectWindow("ROI Manager"); 
        run("Close"); 
    }
    run("Collect Garbage");
}