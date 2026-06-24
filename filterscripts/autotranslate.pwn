/*
 * AutoTranslate - STANDALONE Filterscript
 * Powered by LibreTranslate (Open Source Machine Translation)
 *
 * Diambil dari NoverraGamemode (gamemodes/legacy/system/AutoTranslate.inc)
 * lalu dibuat self-contained: hanya butuh a_samp, tanpa YSI/zcmd/sscanf
 * atau variabel gamemode apa pun. Bisa langsung dipasang sebagai filterscript.
 *
 * Cara pakai sebagai dev:
 *   TranslateText(text, fromLang, toLang, callback, playerid, extraData);
 *
 * Command in-game (contoh siap pakai):
 *   /translate <lang> <text>   - translate teks ke bahasa <lang> (sumber auto-detect)
 *   /tme <text>                - terjemahkan action /me dari id -> en (nearby)
 *   /translatelang             - list bahasa yang didukung
 *
 * Pasang: tambahkan "autotranslate" ke baris filterscripts di server.cfg
 */

#include <a_samp>

// ============================================================================
// CONFIGURATION
// ============================================================================

#define TRANSLATE_API_HOST      "translate.novaterra.my.id"
#define TRANSLATE_TIMEOUT       5000
#define TRANSLATE_MAX_LENGTH    256
#define MAX_TRANSLATE_REQUESTS  100

// Colors
#define COLOR_TRANSLATE_ACTION  0xC2A2DAFF
#define COLOR_TRANSLATE_INFO    0x33CCFFAA
#define COLOR_RED               0xFF0000FF
#define COLOR_GREY              0xAFAFAFAA
#define COLOR_YELLOW            0xFFFF00FF
#define COLOR_WHITE             0xFFFFFFFF
#define COLOR_LIME              0x00FF00FF

// isnull macro (biasanya dari sscanf/YSI; sediakan sendiri agar standalone)
#if !defined isnull
    #define isnull(%1) ((!(%1[0])) || (((%1[0]) == '\1') && (!(%1[1]))))
#endif

// ============================================================================
// DATA STRUCTURES
// ============================================================================

enum E_TRANSLATE_REQUEST
{
    trActive,
    trPlayerID,
    trCallback[32],
    trExtraData,
    trTimestamp
}

new TranslateRequests[MAX_TRANSLATE_REQUESTS][E_TRANSLATE_REQUEST];

// ============================================================================
// FORWARD DECLARATIONS
// ============================================================================

forward OnTranslateResponse(requestid, response_code, data[]);
forward OnTranslateHealthCheck(index, response_code, data[]);
forward OnDetectResponse(index, response_code, data[]);
forward OnLanguagesResponse(index, response_code, data[]);

// ============================================================================
// INITIALIZATION
// ============================================================================

public OnFilterScriptInit()
{
    print("========================================");
    print("[AutoTranslate] Initializing...");
    printf("[AutoTranslate] API: http://%s", TRANSLATE_API_HOST);

    // Reset all request slots
    for(new i = 0; i < MAX_TRANSLATE_REQUESTS; i++)
    {
        TranslateRequests[i][trActive] = 0;
    }

    // Test connection
    new url[128];
    format(url, sizeof(url), "%s/health", TRANSLATE_API_HOST);
    HTTP(0, HTTP_GET, url, "", "OnTranslateHealthCheck");

    print("[AutoTranslate] System ready!");
    print("========================================");
    return 1;
}

public OnFilterScriptExit()
{
    print("[AutoTranslate] Unloaded.");
    return 1;
}

public OnTranslateHealthCheck(index, response_code, data[])
{
    #pragma unused index, data

    if(response_code == 200)
        print("[AutoTranslate] Connection successful");
    else
        printf("[AutoTranslate] Connection failed (code: %d)", response_code);

    return 1;
}

// ============================================================================
// MAIN TRANSLATION FUNCTION
// ============================================================================

/**
 * TranslateText - Translate text from one language to another
 *
 * @param text[]        Text to translate
 * @param fromLang[]    Source language code ("auto" untuk auto-detect, "id" untuk Indonesia)
 * @param toLang[]      Target language code ("en", "es", "fr", "de", dst)
 * @param callback[]    Nama callback yang dipanggil saat selesai
 * @param playerid      Player ID (opsional, INVALID_PLAYER_ID jika bukan per-player)
 * @param extraData     Data integer tambahan untuk callback (opsional)
 *
 * @return Request ID (>= 0) sukses, -1 gagal
 *
 * Signature callback:
 *   forward YourCallback(requestid, playerid, success, const translatedText[], extraData);
 */
stock TranslateText(const text[], const fromLang[] = "id", const toLang[] = "en", const callback[] = "", playerid = INVALID_PLAYER_ID, extraData = 0)
{
    if(isnull(text))
    {
        print("[AutoTranslate] ERROR: Empty text");
        return -1;
    }

    if(strlen(text) > TRANSLATE_MAX_LENGTH)
    {
        printf("[AutoTranslate] ERROR: Text too long (max %d chars)", TRANSLATE_MAX_LENGTH);
        return -1;
    }

    if(isnull(callback))
    {
        print("[AutoTranslate] ERROR: No callback specified");
        return -1;
    }

    // Cari slot request kosong
    new requestid = -1;
    for(new i = 0; i < MAX_TRANSLATE_REQUESTS; i++)
    {
        if(!TranslateRequests[i][trActive])
        {
            requestid = i;
            break;
        }
    }

    if(requestid == -1)
    {
        printf("[AutoTranslate] ERROR: No free slots (max: %d)", MAX_TRANSLATE_REQUESTS);
        return -1;
    }

    // Simpan data request
    TranslateRequests[requestid][trActive] = 1;
    TranslateRequests[requestid][trPlayerID] = playerid;
    TranslateRequests[requestid][trExtraData] = extraData;
    TranslateRequests[requestid][trTimestamp] = gettime();
    format(TranslateRequests[requestid][trCallback], 32, "%s", callback);

    // Siapkan URL
    new url[512];
    new encodedText[TRANSLATE_MAX_LENGTH * 3];

    format(encodedText, sizeof(encodedText), "%s", text);
    URLEncode(encodedText, sizeof(encodedText));

    format(url, sizeof(url),
        "%s/translate?text=%s&from=%s&to=%s",
        TRANSLATE_API_HOST,
        encodedText,
        fromLang,
        toLang
    );

    HTTP(requestid, HTTP_GET, url, "", "OnTranslateResponse");
    return requestid;
}

// ============================================================================
// HTTP RESPONSE HANDLER
// ============================================================================

public OnTranslateResponse(requestid, response_code, data[])
{
    if(requestid < 0 || requestid >= MAX_TRANSLATE_REQUESTS)
    {
        printf("[AutoTranslate] ERROR: Invalid request ID %d", requestid);
        return 0;
    }

    if(!TranslateRequests[requestid][trActive])
    {
        printf("[AutoTranslate] ERROR: Request %d not active", requestid);
        return 0;
    }

    new playerid = TranslateRequests[requestid][trPlayerID];
    new extraData = TranslateRequests[requestid][trExtraData];
    new callback[32];
    format(callback, sizeof(callback), "%s", TranslateRequests[requestid][trCallback]);

    new success = 0;
    new translatedText[TRANSLATE_MAX_LENGTH];

    if(response_code == 200 && !isnull(data))
    {
        success = 1;
        // Guard: truncate jika response melebihi buffer
        new dataLen = strlen(data);
        if(dataLen >= TRANSLATE_MAX_LENGTH)
            dataLen = TRANSLATE_MAX_LENGTH - 1;
        strmid(translatedText, data, 0, dataLen, TRANSLATE_MAX_LENGTH);

        // Bersihkan newline
        for(new i = 0; i < strlen(translatedText); i++)
        {
            if(translatedText[i] == '\n' || translatedText[i] == '\r')
                translatedText[i] = ' ';
        }
    }
    else
    {
        format(translatedText, sizeof(translatedText), "");
    }

    CallLocalFunction(callback, "ddis[256]d", requestid, playerid, success, translatedText, extraData);

    TranslateRequests[requestid][trActive] = 0;
    return 1;
}

// ============================================================================
// HELPER FUNCTIONS
// ============================================================================

/**
 * DetectLanguage - Detect bahasa dari teks
 */
stock DetectLanguage(const text[], const callback[])
{
    if(isnull(text) || isnull(callback))
        return 0;

    new url[512];
    new encodedText[TRANSLATE_MAX_LENGTH * 3];

    format(encodedText, sizeof(encodedText), "%s", text);
    URLEncode(encodedText, sizeof(encodedText));

    format(url, sizeof(url), "%s/detect?text=%s", TRANSLATE_API_HOST, encodedText);
    HTTP(0, HTTP_GET, url, "", "OnDetectResponse");
    return 1;
}

public OnDetectResponse(index, response_code, data[])
{
    #pragma unused index

    if(response_code == 200 && !isnull(data))
        printf("[AutoTranslate] Detected language: %s", data);

    return 1;
}

/**
 * GetSupportedLanguages - List bahasa yang didukung
 */
stock GetSupportedLanguages()
{
    new url[128];
    format(url, sizeof(url), "%s/languages", TRANSLATE_API_HOST);
    HTTP(0, HTTP_GET, url, "", "OnLanguagesResponse");
    return 1;
}

public OnLanguagesResponse(index, response_code, data[])
{
    #pragma unused index

    if(response_code == 200)
    {
        print("[AutoTranslate] Supported languages:");
        print(data);
    }

    return 1;
}

/**
 * URLEncode - Encode teks untuk URL
 */
stock URLEncode(string[], maxlength = sizeof(string))
{
    new output[768]; // TRANSLATE_MAX_LENGTH * 3
    new pos = 0;
    new len = strlen(string);

    for(new i = 0; i < len; i++)
    {
        if(pos >= sizeof(output) - 4)
            break;

        new ch = string[i];

        if((ch >= 'A' && ch <= 'Z') ||
           (ch >= 'a' && ch <= 'z') ||
           (ch >= '0' && ch <= '9') ||
           ch == '-' || ch == '_' || ch == '.' || ch == '~')
        {
            output[pos++] = ch;
        }
        else if(ch == ' ')
        {
            output[pos++] = '+';
        }
        else
        {
            new hex[4];
            format(hex, sizeof(hex), "%%%02X", ch & 0xFF);
            output[pos++] = hex[0];
            output[pos++] = hex[1];
            output[pos++] = hex[2];
        }
    }

    output[pos] = EOS;

    new copyLen = pos < (maxlength - 1) ? pos : (maxlength - 1);
    strmid(string, output, 0, copyLen, maxlength);
    string[copyLen] = EOS;
    return 1;
}

/**
 * GetLanguageName - Nama lengkap bahasa dari kode
 */
stock GetLanguageName(const code[])
{
    new name[32];

    if(!strcmp(code, "en", true)) format(name, sizeof(name), "English");
    else if(!strcmp(code, "id", true)) format(name, sizeof(name), "Indonesian");
    else if(!strcmp(code, "es", true)) format(name, sizeof(name), "Spanish");
    else if(!strcmp(code, "fr", true)) format(name, sizeof(name), "French");
    else if(!strcmp(code, "de", true)) format(name, sizeof(name), "German");
    else if(!strcmp(code, "pt", true)) format(name, sizeof(name), "Portuguese");
    else if(!strcmp(code, "it", true)) format(name, sizeof(name), "Italian");
    else if(!strcmp(code, "nl", true)) format(name, sizeof(name), "Dutch");
    else if(!strcmp(code, "ru", true)) format(name, sizeof(name), "Russian");
    else if(!strcmp(code, "zh", true)) format(name, sizeof(name), "Chinese");
    else if(!strcmp(code, "ja", true)) format(name, sizeof(name), "Japanese");
    else if(!strcmp(code, "ko", true)) format(name, sizeof(name), "Korean");
    else if(!strcmp(code, "ar", true)) format(name, sizeof(name), "Arabic");
    else if(!strcmp(code, "auto", true)) format(name, sizeof(name), "Auto-Detect");
    else format(name, sizeof(name), "Unknown");

    return name;
}

// ============================================================================
// IN-GAME COMMANDS (standalone, pakai OnPlayerCommandText)
// ============================================================================

public OnPlayerCommandText(playerid, cmdtext[])
{
    // /translate <lang> <text>
    if(!strcmp(cmdtext, "/translate", true, 10))
    {
        new params[144];
        if(strlen(cmdtext) > 11)
            strmid(params, cmdtext, 11, strlen(cmdtext), sizeof(params));

        if(isnull(params))
            return SendClientMessage(playerid, COLOR_GREY, "USAGE: /translate [lang] [text] - contoh: /translate en Halo dunia");

        // Pisahkan kata pertama (lang) dari sisa (text)
        new toLang[8], text[128], idx = 0;
        while(params[idx] && params[idx] != ' ' && idx < 7)
        {
            toLang[idx] = params[idx];
            idx++;
        }
        toLang[idx] = EOS;

        if(params[idx] == ' ') idx++;
        if(isnull(toLang) || !params[idx])
            return SendClientMessage(playerid, COLOR_GREY, "USAGE: /translate [lang] [text] - contoh: /translate en Halo dunia");

        strmid(text, params, idx, strlen(params), sizeof(text));

        SendClientMessage(playerid, COLOR_GREY, "* Translating...");
        TranslateText(text, "auto", toLang, "OnTranslateTestComplete", playerid);
        return 1;
    }

    // /tme <text>  - action /me yang diterjemahkan id -> en
    if(!strcmp(cmdtext, "/tme", true, 4))
    {
        new text[144];
        if(strlen(cmdtext) > 5)
            strmid(text, cmdtext, 5, strlen(cmdtext), sizeof(text));

        if(isnull(text))
            return SendClientMessage(playerid, COLOR_GREY, "USAGE: /tme [action text]");

        if(strlen(text) > TRANSLATE_MAX_LENGTH)
            return SendClientMessage(playerid, COLOR_RED, "Error: Text too long");

        SendClientMessage(playerid, COLOR_GREY, "* Translating...");
        TranslateText(text, "id", "en", "OnTMEComplete", playerid);
        return 1;
    }

    // /translatelang
    if(!strcmp(cmdtext, "/translatelang", true))
    {
        SendClientMessage(playerid, COLOR_YELLOW, "=== Supported Languages ===");
        SendClientMessage(playerid, COLOR_WHITE, "Powered by LibreTranslate (Open Source)");
        SendClientMessage(playerid, COLOR_LIME, "* English (en)  * Indonesian (id)  * Spanish (es)");
        SendClientMessage(playerid, COLOR_LIME, "* French (fr)  * German (de)  ... gunakan 'auto' untuk deteksi otomatis");
        return 1;
    }

    return 0;
}

// ============================================================================
// COMMAND CALLBACKS
// ============================================================================

forward OnTranslateTestComplete(requestid, playerid, success, const translatedText[], extraData);
public OnTranslateTestComplete(requestid, playerid, success, const translatedText[], extraData)
{
    #pragma unused requestid, extraData

    if(!IsPlayerConnected(playerid))
        return 0;

    if(success)
    {
        new string[256];
        format(string, sizeof(string), "Translation: %s", translatedText);
        SendClientMessage(playerid, COLOR_TRANSLATE_INFO, string);
    }
    else
    {
        SendClientMessage(playerid, COLOR_RED, "Translation failed");
    }
    return 1;
}

forward OnTMEComplete(requestid, playerid, success, const translatedText[], extraData);
public OnTMEComplete(requestid, playerid, success, const translatedText[], extraData)
{
    #pragma unused requestid, extraData

    if(!IsPlayerConnected(playerid))
        return 0;

    if(!success || isnull(translatedText))
    {
        SendClientMessage(playerid, COLOR_RED, "* Translation failed");
        return 1;
    }

    new name[MAX_PLAYER_NAME], string[256];
    GetPlayerName(playerid, name, sizeof(name));
    format(string, sizeof(string), "** %s %s", name, translatedText);

    // Kirim nearby (radius 20.0)
    SendNearbyMessage(playerid, 20.0, COLOR_TRANSLATE_ACTION, string);
    return 1;
}

// ============================================================================
// UTIL: kirim pesan ke pemain di sekitar (pengganti dependensi gamemode)
// ============================================================================

stock SendNearbyMessage(playerid, Float:range, color, const message[])
{
    new Float:x, Float:y, Float:z, interior, world;
    GetPlayerPos(playerid, x, y, z);
    interior = GetPlayerInterior(playerid);
    world = GetPlayerVirtualWorld(playerid);

    for(new i = 0; i < MAX_PLAYERS; i++)
    {
        if(!IsPlayerConnected(i)) continue;
        if(GetPlayerInterior(i) != interior) continue;
        if(GetPlayerVirtualWorld(i) != world) continue;
        if(!IsPlayerInRangeOfPoint(i, range, x, y, z)) continue;

        SendClientMessage(i, color, message);
    }
    return 1;
}
