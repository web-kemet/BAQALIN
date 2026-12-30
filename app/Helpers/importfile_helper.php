<?php

/**
 * Builds the item import template header line.
 *
 * @param string $delimiter ',' (default, international CSV) or ';' (Excel with Turkish/European list separators)
 */
function generateImportItemsCsv(array $stockLocations, array $attributes, string $delimiter = ','): string
{
    $csvHeaders = pack('CCC', 0xef, 0xbb, 0xbf);    // Encode the Byte-Order Mark (BOM) so that UTF-8 File headers display properly in Microsoft Excel
    $csvHeaders .= str_replace(',', $delimiter, 'Id,Barcode,"Item Name",Category,"Supplier ID","Cost Price","Unit Price","Tax 1 Name","Tax 1 Percent","Tax 2 Name","Tax 2 Percent","Reorder Level",Description,"Allow Alt Description","Item has Serial Number",Image,HSN');
    $csvHeaders .= generateStockLocationHeaders($stockLocations, $delimiter);
    $csvHeaders .= generateAttributeHeaders($attributes, $delimiter);

    return $csvHeaders;
}

function generateStockLocationHeaders(array $locations, string $delimiter = ','): string
{
    $locationHeaders = '';

    foreach ($locations as $locationName) {
        $locationHeaders .= $delimiter . '"location_' . $locationName . '"';
    }

    return $locationHeaders;
}

function generateAttributeHeaders(array $attributeNames, string $delimiter = ','): string
{
    $attributeHeaders = '';
    unset($attributeNames[-1]);

    foreach ($attributeNames as $attributeName) {
        $attributeHeaders .= $delimiter . '"attribute_' . $attributeName . '"';
    }

    return $attributeHeaders;
}

/**
 * Chooses the separator of a CSV file from its header line: ';' when semicolons outnumber commas
 * (Excel with Turkish or most European regional settings), otherwise ','.
 */
function detectCsvDelimiter(string $headerLine): string
{
    return substr_count($headerLine, ';') > substr_count($headerLine, ',') ? ';' : ',';
}

/**
 * Processes a CSV file and returns it.
 * @return array A multidimensional array of rows found within the file and their associative key/value pairs.
 */
function getCsvFile(string $fileName, array &$failedLines = [], array &$headers = []): array
{
    $csvRows = [];

    if (($csvFile = fopen($fileName, 'r')) !== false) {
        helper('security');

        // Skip Byte-Order Mark
        if (bomExists($csvFile)) {
            fseek($csvFile, 3);
        }

        // Accept both ',' and ';' separated files: read the header line, then rewind to the start of the data.
        $dataStart = ftell($csvFile);
        $delimiter = detectCsvDelimiter((string) fgets($csvFile));
        fseek($csvFile, $dataStart);

        $parsedHeaders = fgetcsv($csvFile, 0, $delimiter);

        if (!is_array($parsedHeaders) || $parsedHeaders === [null]) {
            fclose($csvFile);

            return $csvRows;
        }

        $headers = $parsedHeaders;
        $rowIndex = 0;

        while (($row = fgetcsv($csvFile, 0, $delimiter)) !== false) {
            if ($row !== [null]) {
                if (is_array($row) && count($headers) === count($row)) {
                    $csvRows[$rowIndex] = array_combine($headers, $row);
                } else {
                    $failedLines[] = $rowIndex + 2;
                }
            }

            ++$rowIndex;
        }

        fclose($csvFile);
    }

    return $csvRows;
}

function bomExists(mixed &$fileHandle): bool
{
    $candidate = fread($fileHandle, 3);

    rewind($fileHandle);

    $bom = pack('CCC', 0xef, 0xbb, 0xbf);

    return 0 === strncmp($candidate, $bom, 3);
}

/**
 * Checks that the parsed item import rows expose the columns the current
 * template requires. A file whose header row does not match the template
 * (for example when the "Id" column is missing, an attribute column was
 * renamed, or a stock location was added since the file was last downloaded)
 * would otherwise trigger "Undefined array key" errors while building each
 * item. The required columns are derived from generateImportItemsCsv(),
 * the same function that builds the downloadable template, so location and
 * attribute columns stay in sync automatically.
 *
 * @param array $csvRows Rows returned by getCsvFile().
 * @param array $stockLocations Stock locations, as returned by Stock_location::get_allowed_locations().
 * @param array $attributeNames Attribute definition names, as returned by Attribute::get_definition_names().
 * @return bool True when the required columns are present.
 */
function csvImportHasRequiredItemHeaders(array $csvRows, array $stockLocations, array $attributeNames): bool
{
    if (empty($csvRows)) {
        return false;
    }

    $templateHeaderLine = substr(generateImportItemsCsv($stockLocations, $attributeNames), 3);
    $requiredHeaders = str_getcsv($templateHeaderLine, ',', '"', '\\');

    $presentHeaders = array_keys(reset($csvRows));

    return empty(array_diff($requiredHeaders, $presentHeaders));
}
