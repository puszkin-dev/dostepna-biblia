using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Sockets;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Runtime.Versioning;
using System.Security.Cryptography;
using System.Speech.Synthesis;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

[assembly: AssemblyVersion("1.1.5.3")]
[assembly: AssemblyFileVersion("1.1.5.3")]
[assembly: AssemblyInformationalVersion("1.1.5.3")]
[assembly: TargetFramework(".NETFramework,Version=v4.8")]

internal static class Liturgia
{
    private static readonly CultureInfo Polish = CultureInfo.GetCultureInfo("pl-PL");
    private static readonly Uri Site = new Uri("https://twojabiblia.pl/");
    private static readonly Uri Lectionary = new Uri("https://liturgia.wiara.pl/");
    private static readonly HttpClient Http = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
    private const string Missing = "TwojaBiblia.pl nie udostępnia czytań dla tej daty.";
    private const string Source = "Źródło: TwojaBiblia.pl. Biblia Tysiąclecia, wydanie V.";
    // TwojaBiblia.pl publishes only the Mass during the Night on 25 December.
    private static readonly string[] ChristmasMasses = { "Msza o świcie", "Msza w dzień" };
    private const string ChristmasSource =
        "Źródło Mszy w nocy: TwojaBiblia.pl. Biblia Tysiąclecia, wydanie V.\r\n" +
        "Źródło Mszy o świcie i Mszy w dzień: liturgia.wiara.pl, lekcjonarz z 2015 roku.";
    private const string ChristmasMissing =
        "Nie udało się pobrać czytań Mszy o świcie i Mszy w dzień z liturgia.wiara.pl. " +
        "Sprawdź połączenie i spróbuj ponownie.";
    private const string HolySaturdayNote =
        "W Wielką Sobotę Kościół trwa przy grobie Pana, rozważając Jego mękę i śmierć, " +
        "i w ciągu dnia nie sprawuje Mszy Świętej. Dlatego sama Wielka Sobota nie ma własnych czytań mszalnych. " +
        "Po zapadnięciu zmroku rozpoczyna się Wigilia Paschalna, która należy już " +
        "do Niedzieli Zmartwychwstania Pańskiego.";
    private const string HolySaturdayVigil = " Poniżej znajdziesz czytania Wigilii Paschalnej.";
    private const string HolySaturdayMissing =
        " TwojaBiblia.pl nie udostępnia na tę datę czytań Wigilii Paschalnej.";

    [STAThread]
    private static void Main()
    {
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new ReaderWindow());
    }

    internal enum Part { All, First, Second, Psalm, Acclamation, Gospel }

    private static readonly Regex SectionHeadings = new Regex(
        @"^(?:(?:(?<First>PIERWSZE CZYTANIE|I CZYTANIE)|(?<Second>DRUGIE CZYTANIE|II CZYTANIE)|" +
        // The Easter Vigil numbers its psalms and has readings three to eight, which only end
        // the previous section.
        @"(?:TRZECIE|CZWARTE|PIĄTE|SZÓSTE|SIÓDME|ÓSME) CZYTANIE|" +
        @"(?<Psalm>(?:\d+[ \t]+)?(?:PSALM RESPONSORYJNY|PSALM))|(?<Acclamation>ŚPIEW PRZED EWANGELIĄ|AKLAMACJA)|" +
        @"(?<Gospel>EWANGELIA)|(?<Mass>MSZA))(?=[ \t]*(?:\(|\r?$|[–:])|[ \t]+(?:W CZASIE|DŁUŻSZA|KRÓTSZA|WERSJA)\b)|" +
        // Mass titles such as "MSZA W NOCY (PASTERKA)" are written in capitals on their own line.
        @"(?<Mass>(?-i:MSZA[ \t][^\r\n\p{Ll}]*))(?=\r?$))",
        RegexOptions.Multiline | RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    // Feast pages with a Vigil Mass point to its readings with a "kliknij TUTAJ" link that no longer
    // works. The sentence before the link is removed too when it only announces the Vigil Mass.
    private static readonly Regex VigilNotice = new Regex(
        @"^(?:[^\r\n]*?wigili[^\r\n]*?\.[ \t]+)?Jeśli chcesz zapoznać się z[^\r\n]*?kliknij[ \t]+TUTAJ\.?[ \t]*(?:\r\n)*",
        RegexOptions.Multiline | RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    internal static async Task<string> ReadDay(DateTime date, Part part = Part.All)
    {
        string content = await ReadPublishedDay(date).ConfigureAwait(false);
        string note = null;
        if (date == EasterSunday(date.Year).AddDays(-1))
            note = HolySaturdayNote + (content == null ? HolySaturdayMissing : HolySaturdayVigil);
        else if (content == null)
            return null;

        bool christmas = date.Month == 12 && date.Day == 25;
        if (content != null && christmas)
        {
            string masses = await ReadChristmasMasses(date, content).ConfigureAwait(false);
            if (masses.Length != 0)
                content += "\r\n\r\n" + masses;
        }
        if (content != null && part != Part.All)
            content = SelectPart(content, part);
        string text = date.ToString("dddd, d MMMM yyyy", Polish);
        if (note != null)
            text += "\r\n\r\n" + note;
        if (content != null)
            text += "\r\n\r\n" + content + "\r\n\r\n" + (christmas ? ChristmasSource : Source);
        return text;
    }

    // Returns the readings published by TwojaBiblia.pl for the date, or null when it has none.
    private static async Task<string> ReadPublishedDay(DateTime date)
    {
        var monthUrl = new Uri(Site, string.Format(CultureInfo.InvariantCulture,
            "wp-json/post-calendar/v1/month?year={0}&month={1}", date.Year, date.Month));
        string json = await Http.GetStringAsync(monthUrl).ConfigureAwait(false);
        if (json.Trim() == "[]")
            return null;

        var days = new JavaScriptSerializer().Deserialize<Dictionary<string, ReadingLink>>(json);
        ReadingLink entry;
        if (!days.TryGetValue(date.Day.ToString(CultureInfo.InvariantCulture), out entry))
            return null;

        Uri readingUrl;
        string datePath = "/czytanie/" + date.ToString("yyyy/MM/dd/", CultureInfo.InvariantCulture);
        if (entry == null || !Uri.TryCreate(entry.url, UriKind.Absolute, out readingUrl) ||
            readingUrl.Scheme != "https" || readingUrl.Host != Site.Host ||
            !readingUrl.AbsolutePath.StartsWith(datePath, StringComparison.Ordinal))
            throw new FormatException("Adres czytań nie zgadza się z wybraną datą.");

        string html = await Http.GetStringAsync(readingUrl).ConfigureAwait(false);
        return VigilNotice.Replace(ExtractReadings(html), "");
    }

    // Anonymous Gregorian algorithm (Meeus/Jones/Butcher).
    internal static DateTime EasterSunday(int year)
    {
        int a = year % 19, b = year / 100, c = year % 100;
        int d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3;
        int h = (19 * a + b - d - g + 15) % 30;
        int i = c / 4, k = c % 4;
        int l = (32 + 2 * e + 2 * i - h - k) % 7;
        int m = (a + 11 * h + 22 * l) / 451;
        int monthAndDay = h + l - 7 * m + 114;
        return new DateTime(year, monthAndDay / 31, monthAndDay % 31 + 1);
    }

    private static async Task<string> ReadChristmasMasses(DateTime date, string published)
    {
        string datePath = "/kalendarz/67b53.Czytania-mszalne/" +
            date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        var masses = new List<string>();
        try
        {
            string index = null;
            foreach (string mass in ChristmasMasses)
            {
                string title = mass.ToUpper(Polish);
                if (Regex.IsMatch(published, "(?m)^" + Regex.Escape(title) + @"[ \t]*\r?$"))
                    continue;
                if (index == null)
                    index = await Http.GetStringAsync(new Uri(Lectionary, datePath)).ConfigureAwait(false);
                var link = Regex.Match(index, @"<a\s+href=""(" + Regex.Escape(datePath) +
                    @"/(\d+))#Par\d+"">[^<]*?-\s*" + Regex.Escape(mass) + @"\s*</a>", RegexOptions.IgnoreCase);
                if (!link.Success)
                    throw new FormatException("Strona liturgia.wiara.pl nie zawiera czytań: " + mass + ".");
                string html = await Http.GetStringAsync(new Uri(Lectionary, link.Groups[1].Value)).ConfigureAwait(false);
                masses.Add(title + "\r\n\r\n" + ExtractLectionaryPart(html, link.Groups[2].Value));
            }
        }
        catch (HttpRequestException)
        {
            throw new FormatException(ChristmasMissing);
        }
        catch (TaskCanceledException)
        {
            throw new FormatException(ChristmasMissing);
        }
        return string.Join("\r\n\r\n", masses);
    }

    private static string ExtractLectionaryPart(string html, string number)
    {
        int anchor = html.IndexOf("name=\"Par" + number + "\"", StringComparison.Ordinal);
        int start = anchor < 0 ? -1 : html.LastIndexOf("<div class=\"txt__rich-area\">", anchor, StringComparison.Ordinal);
        string block = start < 0 ? null : DivContent(html, start);
        if (block != null)
        {
            // Drop the part title and put each siglum next to its heading, as on TwojaBiblia.pl.
            block = Regex.Replace(block,
                @"(?is)<p\b[^>]*>(?:(?!</p>).)*?content_index_elemenet(?:(?!</p>).)*</p>", "");
            block = Regex.Replace(block,
                @"(?is)<p\b[^>]*\bclass=""block-title""[^>]*>(.*?)</p>\s*<p\b[^>]*\bclass=""bible-verse""[^>]*>(.*?)</p>",
                "<p>$1 ($2)</p>");
            string text = ToPlainText(block);
            if (text.IndexOf("PSALM", StringComparison.OrdinalIgnoreCase) >= 0 &&
                text.IndexOf("EWANGELIA", StringComparison.OrdinalIgnoreCase) >= 0)
                return text;
        }
        throw new FormatException("Strona liturgia.wiara.pl zmieniła układ lub nie zawiera pełnego tekstu czytań.");
    }

    private static string SelectPart(string text, Part part)
    {
        MatchCollection headings = SectionHeadings.Matches(text);
        var sections = new List<string>();
        string group = part.ToString();
        int masses = 0;
        foreach (Match heading in headings)
        {
            if (heading.Groups["Mass"].Success)
                masses++;
        }
        // On days with several Masses each selected part is preceded by the title of its Mass.
        string mass = null;
        bool labelled = false;
        for (int index = 0; index < headings.Count; index++)
        {
            Match heading = headings[index];
            int end = index + 1 < headings.Count ? headings[index + 1].Index : text.Length;
            if (heading.Groups["Mass"].Success)
            {
                int lineEnd = text.IndexOf('\r', heading.Index, end - heading.Index);
                mass = text.Substring(heading.Index, (lineEnd < 0 ? end : lineEnd) - heading.Index).Trim();
                labelled = false;
                continue;
            }
            if (!heading.Groups[group].Success)
                continue;
            if (masses > 1 && mass != null && !labelled)
            {
                sections.Add(mass);
                labelled = true;
            }
            sections.Add(text.Substring(heading.Index, end - heading.Index).Trim());
        }
        if (sections.Count == 0)
            throw new FormatException("Wybrana część liturgii nie jest dostępna dla tej daty.");
        return string.Join("\r\n\r\n", sections);
    }

    private sealed class ReadingLink
    {
        public string url { get; set; }
    }

    private static string ExtractReadings(string html)
    {
        var startPatterns = new[] {
            // The reading is usually printed in a justified block, with either an inline title or a heading.
            new Regex(@"<div\b[^>]*style=""\s*text-align\s*:\s*justify\s*;?\s*""[^>]*>", RegexOptions.IgnoreCase),
            // Some pages, such as the Easter Vigil, have the readings directly in the post content.
            new Regex(@"<div\b[^>]*\bitemprop=""text""[^>]*>", RegexOptions.IgnoreCase)
        };
        foreach (Regex startPattern in startPatterns)
        {
            foreach (Match start in startPattern.Matches(html))
            {
                string block = DivContent(html, start.Index);
                if (block == null)
                    continue;
                string text = ToPlainText(block);
                if (text.IndexOf("PSALM", StringComparison.OrdinalIgnoreCase) >= 0 &&
                    text.IndexOf("EWANGELIA", StringComparison.OrdinalIgnoreCase) >= 0)
                    return text;
            }
        }
        throw new FormatException("Strona zmieniła układ lub nie zawiera pełnego tekstu czytań.");
    }

    // Returns the markup inside the div that opens at the given index, or null if the div is not closed.
    private static string DivContent(string html, int start)
    {
        var divPattern = new Regex(@"</?div\b[^>]*>", RegexOptions.IgnoreCase);
        int begin = html.IndexOf('>', start) + 1;
        int depth = 1;
        for (Match tag = divPattern.Match(html, begin); tag.Success; tag = tag.NextMatch())
        {
            depth += tag.Value[1] == '/' ? -1 : 1;
            if (depth == 0)
                return html.Substring(begin, tag.Index - begin);
        }
        return null;
    }

    private static string ToPlainText(string html)
    {
        string text = Regex.Replace(html, @"(?is)<!--.*?-->|<(script|style)\b[^>]*>.*?</\1\s*>", "");
        text = Regex.Replace(text, @"\s+", " ");
        text = Regex.Replace(text, @"(?i)<br\b[^>]*>", "\n");
        text = Regex.Replace(text, @"(?i)</(?:p|div|li|h[1-6])\s*>", "\n\n");
        text = WebUtility.HtmlDecode(Regex.Replace(text, @"<[^>]*>", "")).Replace('\u00a0', ' ');
        text = Regex.Replace(text, @"[ \t]*\n[ \t]*", "\n");
        return Regex.Replace(text.Trim(), @"\n{3,}", "\n\n").Replace("\n", "\r\n");
    }

    private static ComboBox SelectionList(string name)
    {
        return new ComboBox { AccessibleName = name, DropDownStyle = ComboBoxStyle.DropDownList };
    }

    private static TextBox ReadingBox(string name)
    {
        return new TextBox {
            AccessibleName = name, AccessibleRole = AccessibleRole.Text, ReadOnly = true, Multiline = true,
            ScrollBars = ScrollBars.Vertical, Dock = DockStyle.Fill, TabIndex = 2
        };
    }

    private static Control AddField(FlowLayoutPanel bar, string caption, Control field, int width)
    {
        var group = new FlowLayoutPanel {
            AutoSize = true, FlowDirection = FlowDirection.TopDown, WrapContents = false,
            Margin = new Padding(0, 0, 12, 8), TabIndex = bar.Controls.Count, TabStop = false
        };
        group.Controls.Add(new Label {
            Text = caption, AutoSize = true, TabIndex = 0, Margin = new Padding(0, 0, 0, 4)
        });
        field.Width = width;
        field.Margin = Padding.Empty;
        field.TabIndex = 1;
        group.Controls.Add(field);
        bar.Controls.Add(group);
        return group;
    }

    private static void AddToolbarButtons(FlowLayoutPanel bar, params Button[] buttons)
    {
        foreach (Button button in buttons)
        {
            button.TabIndex = bar.Controls.Count;
            button.Margin = new Padding(0, 22, 8, 8);
            bar.Controls.Add(button);
        }
    }

    private static TableLayoutPanel ReadingLayout(FlowLayoutPanel bar, Control result, Label status)
    {
        var layout = new TableLayoutPanel {
            Dock = DockStyle.Fill, Padding = new Padding(16), ColumnCount = 1, RowCount = 3
        };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        result.TabIndex = 1;
        status.Margin = new Padding(3, 8, 3, 0);
        layout.Controls.Add(bar, 0, 0);
        layout.Controls.Add(result, 0, 1);
        layout.Controls.Add(status, 0, 2);
        return layout;
    }

    private static void FocusReading(TextBox box)
    {
        box.Select(0, 0);
        box.Focus();
        box.ScrollToCaret();
    }

    private static void SaveText(IWin32Window owner, Label status, string title, string name, string text)
    {
        using (var dialog = new SaveFileDialog {
            Title = title, Filter = "Pliki tekstowe (*.txt)|*.txt", DefaultExt = "txt",
            AddExtension = true, RestoreDirectory = true, FileName = name + ".txt"
        })
        {
            if (dialog.ShowDialog(owner) != DialogResult.OK)
                return;
            try
            {
                File.WriteAllText(dialog.FileName, text, new UTF8Encoding(true));
                status.Text = "Zapisano " + Path.GetFileName(dialog.FileName);
            }
            catch (IOException error)
            {
                ShowMessage(owner, status, "Nie udało się zapisać pliku. " + error.Message);
            }
            catch (UnauthorizedAccessException)
            {
                ShowMessage(owner, status, "Brak uprawnień do zapisu w tej lokalizacji. Wybierz inny folder.");
            }
        }
    }

    private static void ShowMessage(IWin32Window owner, Label status, string message)
    {
        status.Text = message;
        MessageBox.Show(owner, message, "Dostępna Biblia", MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    private enum SpeechPlaybackState { Idle, Preparing, Playing, Paused }

    private sealed class SpeechSettingsFile
    {
        public string Engine { get; set; }
        public string SystemVoice { get; set; }
        public string CoreVoiceId { get; set; }
        public string CoreVoiceName { get; set; }
        public string Sapi4VoiceId { get; set; }
        public string Sapi4VoiceName { get; set; }
        public int RatePercent { get; set; }
        public int VolumePercent { get; set; }
        public bool ReadVerseNumbers { get; set; }
        public string ProtectedApiKey { get; set; }
        public string ElevenVoiceId { get; set; }
        public string ElevenVoiceName { get; set; }

        public SpeechSettingsFile()
        {
            Engine = "core";
            RatePercent = 100;
            VolumePercent = 100;
            ReadVerseNumbers = true;
        }
    }

    private sealed class SpeechSettings
    {
        private static readonly byte[] ApiKeyEntropy = Encoding.UTF8.GetBytes(
            "Dostępna Biblia - klucz API ElevenLabs");
        private readonly string path = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Dostępna Biblia", "speech-settings.json");
        private SpeechSettingsFile data;

        internal SpeechSettings()
        {
            data = Load();
            data.RatePercent = Math.Max(50, Math.Min(200, data.RatePercent));
            data.VolumePercent = Math.Max(0, Math.Min(100, data.VolumePercent));
            if (data.Engine == "windows")
                data.Engine = "sapi5";
            if (data.Engine != "core" && data.Engine != "sapi4" &&
                data.Engine != "sapi5" && data.Engine != "elevenlabs")
                data.Engine = "core";
        }

        internal string Engine
        {
            get { return data.Engine; }
            set
            {
                if (value != "core" && value != "sapi4" && value != "sapi5" && value != "elevenlabs")
                    throw new ArgumentException("Nieznany silnik mowy.");
                data.Engine = value;
                Save();
            }
        }

        internal string SystemVoice
        {
            get { return data.SystemVoice; }
            set { data.SystemVoice = value; Save(); }
        }

        internal string CoreVoiceId { get { return data.CoreVoiceId; } }
        internal string CoreVoiceName { get { return data.CoreVoiceName; } }
        internal string Sapi4VoiceId { get { return data.Sapi4VoiceId; } }
        internal string Sapi4VoiceName { get { return data.Sapi4VoiceName; } }

        internal void SetCoreVoice(SpeechVoice voice)
        {
            data.CoreVoiceId = voice == null ? null : voice.Id;
            data.CoreVoiceName = voice == null ? null : voice.Name;
            Save();
        }

        internal void SetSapi4Voice(SpeechVoice voice)
        {
            data.Sapi4VoiceId = voice == null ? null : voice.Id;
            data.Sapi4VoiceName = voice == null ? null : voice.Name;
            Save();
        }

        internal bool MatchesSapi4Voice(SpeechVoice voice)
        {
            return !string.IsNullOrEmpty(Sapi4VoiceId)
                ? string.Equals(voice.Id, Sapi4VoiceId, StringComparison.Ordinal)
                : string.Equals(voice.Name, Sapi4VoiceName, StringComparison.OrdinalIgnoreCase);
        }

        internal int RatePercent
        {
            get { return data.RatePercent; }
            set { data.RatePercent = Math.Max(50, Math.Min(200, value)); Save(); }
        }

        internal int VolumePercent
        {
            get { return data.VolumePercent; }
            set { data.VolumePercent = Math.Max(0, Math.Min(100, value)); Save(); }
        }

        internal bool ReadVerseNumbers
        {
            get { return data.ReadVerseNumbers; }
            set { data.ReadVerseNumbers = value; Save(); }
        }

        internal string ElevenVoiceId { get { return data.ElevenVoiceId; } }
        internal string ElevenVoiceName { get { return data.ElevenVoiceName; } }

        internal string GetApiKey()
        {
            if (string.IsNullOrWhiteSpace(data.ProtectedApiKey))
                return null;
            try
            {
                byte[] encrypted = Convert.FromBase64String(data.ProtectedApiKey);
                byte[] plain = ProtectedData.Unprotect(
                    encrypted, ApiKeyEntropy, DataProtectionScope.CurrentUser);
                string value = Encoding.UTF8.GetString(plain).Trim();
                return value.Length == 0 ? null : value;
            }
            catch (Exception)
            {
                return null;
            }
        }

        internal void SetApiKey(string apiKey)
        {
            byte[] encrypted = ProtectedData.Protect(
                Encoding.UTF8.GetBytes(apiKey.Trim()), ApiKeyEntropy,
                DataProtectionScope.CurrentUser);
            data.ProtectedApiKey = Convert.ToBase64String(encrypted);
            Save();
        }

        internal void ClearApiKey()
        {
            data.ProtectedApiKey = null;
            data.ElevenVoiceId = null;
            data.ElevenVoiceName = null;
            Save();
        }

        internal void SetElevenVoice(ElevenLabsVoice voice)
        {
            data.ElevenVoiceId = voice == null ? null : voice.Id;
            data.ElevenVoiceName = voice == null ? null : voice.Name;
            Save();
        }

        private SpeechSettingsFile Load()
        {
            try
            {
                if (File.Exists(path))
                {
                    string json = File.ReadAllText(path, Encoding.UTF8);
                    var loaded = new JavaScriptSerializer().Deserialize<SpeechSettingsFile>(json);
                    if (loaded != null)
                        return loaded;
                }
            }
            catch (Exception)
            {
            }
            return new SpeechSettingsFile();
        }

        private void Save()
        {
            string folder = Path.GetDirectoryName(path);
            Directory.CreateDirectory(folder);
            string json = new JavaScriptSerializer().Serialize(data);
            string temporary = path + ".tmp";
            File.WriteAllText(temporary, json, new UTF8Encoding(false));
            File.Copy(temporary, path, true);
            File.Delete(temporary);
        }
    }

    private sealed class SpeechEngine
    {
        internal readonly string Id;
        internal readonly string Name;

        internal SpeechEngine(string id, string name)
        {
            Id = id;
            Name = name;
        }

        public override string ToString()
        {
            return Name;
        }
    }

    private sealed class SpeechVoice
    {
        internal readonly string Id;
        internal readonly string Name;
        internal readonly int Index;

        internal SpeechVoice(string id, string name, int index = 0)
        {
            Id = id;
            Name = name;
            Index = index;
        }

        public override string ToString()
        {
            return Name;
        }
    }

    private static class Sapi4
    {
        private static readonly Guid DirectSpeechClass = new Guid("EEE78591-FE22-11D0-8BEF-0060081841DE");

        internal static List<SpeechVoice> GetVoices()
        {
            var voices = new List<SpeechVoice>();
            object voice = null;
            try
            {
                voice = Create();
                voices.AddRange(Enumerate(voice));
            }
            catch (Exception)
            {
                voices.Clear();
            }
            finally
            {
                Release(voice);
            }
            return voices;
        }

        internal static object Create()
        {
            Type type = Type.GetTypeFromCLSID(DirectSpeechClass, false);
            if (type == null)
                throw new InvalidOperationException("SAPI 4 nie jest zainstalowane.");
            return Activator.CreateInstance(type);
        }

        private static IEnumerable<SpeechVoice> Enumerate(object voice)
        {
            int count = Convert.ToInt32(Get(voice, "CountEngines"), CultureInfo.InvariantCulture);
            for (int index = 1; index <= count; index++)
            {
                string name = Convert.ToString(Call(voice, "ModeName", index), CultureInfo.CurrentCulture);
                Guid mode;
                if (!string.IsNullOrWhiteSpace(name) && TryGetModeId(voice, index, out mode))
                    yield return new SpeechVoice(mode.ToString("D"), name.Trim(), index);
            }
        }

        private static bool TryGetModeId(object voice, int index, out Guid mode)
        {
            return Guid.TryParse(Convert.ToString(Call(voice, "ModeID", index), CultureInfo.InvariantCulture), out mode);
        }

        internal static void Select(object voice, SpeechSettings settings)
        {
            // DirectSS can reset the selected mode when Speak first initializes the control.
            Set(voice, "Initialized", 1);
            SpeechVoice selected = Enumerate(voice).FirstOrDefault(settings.MatchesSapi4Voice);
            if (selected == null)
                throw new InvalidOperationException("Wybrany głos SAPI 4 jest niedostępny. Wybierz głos w ustawieniach.");

            Call(voice, "Select", selected.Index);
            int currentIndex = Convert.ToInt32(Get(voice, "CurrentMode"), CultureInfo.InvariantCulture);
            Guid activeMode;
            if (!TryGetModeId(voice, currentIndex, out activeMode) || activeMode.ToString("D") != selected.Id)
                throw new InvalidOperationException("SAPI 4 nie przełączyło się na głos „" + selected.Name + "”.");
        }

        internal static void SetRate(object voice, int percent)
        {
            try
            {
                int minimum = Convert.ToInt32(Get(voice, "MinSpeed"), CultureInfo.InvariantCulture);
                int maximum = Convert.ToInt32(Get(voice, "MaxSpeed"), CultureInfo.InvariantCulture);
                int value = minimum + (int)Math.Round((maximum - minimum) *
                    ((Math.Max(50, Math.Min(200, percent)) - 50) / 150.0));
                Set(voice, "Speed", value);
            }
            catch (Exception)
            {
            }
        }

        internal static void SetVolume(object voice, int percent)
        {
            try { Set(voice, "Volume", Math.Max(0, Math.Min(100, percent))); }
            catch (Exception) { }
        }

        internal static void Speak(object voice, string text) { Call(voice, "Speak", text); }
        internal static void EnableWordPositions(object voice)
        {
            try { Set(voice, "CallBacksEnabled", (short)1); }
            catch (Exception) { }
        }

        internal static int WordPosition(object voice)
        {
            // DirectSS zwraca przesunięcie w bajtach UTF-16. Nie każdy głos je aktualizuje.
            try { return Convert.ToInt32(Get(voice, "LastWordPosition")) / 2; }
            catch (Exception) { return 0; }
        }
        internal static void Stop(object voice) { Call(voice, "AudioReset"); }
        internal static void Pause(object voice) { Call(voice, "AudioPause"); }
        internal static void Resume(object voice) { Call(voice, "AudioResume"); }

        internal static bool? IsSpeaking(object voice)
        {
            foreach (string property in new[] { "Speaking", "IsSpeaking" })
            {
                try { return Convert.ToBoolean(Get(voice, property), CultureInfo.InvariantCulture); }
                catch (Exception) { }
            }
            return null;
        }

        internal static void Release(object voice)
        {
            if (voice != null && Marshal.IsComObject(voice))
            {
                try { Marshal.FinalReleaseComObject(voice); }
                catch (Exception) { }
            }
        }

        private static object Get(object target, string name)
        {
            return target.GetType().InvokeMember(name, BindingFlags.GetProperty, null, target, null,
                CultureInfo.InvariantCulture);
        }

        private static void Set(object target, string name, object value)
        {
            target.GetType().InvokeMember(name, BindingFlags.SetProperty, null, target,
                new[] { value }, CultureInfo.InvariantCulture);
        }

        private static object Call(object target, string name, params object[] arguments)
        {
            return target.GetType().InvokeMember(name, BindingFlags.InvokeMethod, null, target,
                arguments, CultureInfo.InvariantCulture);
        }
    }

    private sealed class ElevenLabsVoice
    {
        internal readonly string Id;
        internal readonly string Name;

        internal ElevenLabsVoice(string id, string name)
        {
            Id = id;
            Name = name;
        }

        public override string ToString() { return Name; }
    }

    private sealed class ElevenLabsVoiceData
    {
        public string voice_id { get; set; }
        public string name { get; set; }
    }

    private sealed class ElevenLabsVoicePage
    {
        public ElevenLabsVoiceData[] voices { get; set; }
        public bool has_more { get; set; }
        public string next_page_token { get; set; }
    }

    private sealed class ElevenLabsException : Exception
    {
        internal ElevenLabsException(string message) : base(message) { }
    }

    private sealed class ElevenLabsClient
    {
        internal const string Model = "eleven_v4";
        private const string Api = "https://api.elevenlabs.io";
        private readonly HttpClient http = new HttpClient {
            Timeout = TimeSpan.FromMinutes(4)
        };

        internal async Task<List<ElevenLabsVoice>> GetVoices(string apiKey, CancellationToken token)
        {
            var result = new List<ElevenLabsVoice>();
            string next = null;
            do
            {
                string address = Api + "/v2/voices?page_size=100&include_total_count=false";
                if (!string.IsNullOrWhiteSpace(next))
                    address += "&next_page_token=" + Uri.EscapeDataString(next);
                using (var request = CreateRequest(HttpMethod.Get, address, apiKey))
                using (HttpResponseMessage response = await http.SendAsync(request, token).ConfigureAwait(false))
                {
                    await EnsureSuccess(response).ConfigureAwait(false);
                    string json = await response.Content.ReadAsStringAsync().ConfigureAwait(false);
                    var page = new JavaScriptSerializer().Deserialize<ElevenLabsVoicePage>(json);
                    if (page == null || page.voices == null)
                        throw new ElevenLabsException("ElevenLabs nie zwrócił listy głosów.");
                    foreach (ElevenLabsVoiceData voice in page.voices)
                    {
                        string id = voice == null ? null : (voice.voice_id ?? "").Trim();
                        string name = voice == null ? null : (voice.name ?? "").Trim();
                        if (!string.IsNullOrWhiteSpace(id) && !string.IsNullOrWhiteSpace(name) &&
                            result.Find(item => item.Id == id) == null)
                            result.Add(new ElevenLabsVoice(id, name));
                    }
                    next = page.has_more ? (page.next_page_token ?? "").Trim() : null;
                }
            } while (!string.IsNullOrWhiteSpace(next));
            result.Sort(delegate(ElevenLabsVoice left, ElevenLabsVoice right) {
                return Polish.CompareInfo.Compare(left.Name, right.Name, CompareOptions.IgnoreCase);
            });
            return result;
        }

        internal async Task DownloadSpeech(
            string apiKey, string voiceId, string text, string output, CancellationToken token)
        {
            using (HttpResponseMessage response = await OpenSpeech(
                apiKey, voiceId, text, token).ConfigureAwait(false))
            using (Stream input = await response.Content.ReadAsStreamAsync().ConfigureAwait(false))
            using (var file = new FileStream(output, FileMode.Create, FileAccess.Write, FileShare.None))
            {
                var buffer = new byte[81920];
                int count;
                while ((count = await input.ReadAsync(buffer, 0, buffer.Length, token).ConfigureAwait(false)) > 0)
                    await file.WriteAsync(buffer, 0, count, token).ConfigureAwait(false);
            }
        }

        internal async Task<HttpResponseMessage> OpenSpeech(
            string apiKey, string voiceId, string text, CancellationToken token)
        {
            var body = new Dictionary<string, object> {
                { "text", text }, { "model_id", Model }, { "language_code", "pl" }
            };
            string json = new JavaScriptSerializer().Serialize(body);
            string address = Api + "/v1/text-to-speech/" + Uri.EscapeDataString(voiceId) +
                "/stream?output_format=mp3_44100_128";
            using (var request = CreateRequest(HttpMethod.Post, address, apiKey))
            {
                request.Content = new StringContent(json, Encoding.UTF8, "application/json");
                request.Headers.TryAddWithoutValidation("Accept", "audio/mpeg");
                HttpResponseMessage response = await http.SendAsync(
                    request, HttpCompletionOption.ResponseHeadersRead, token).ConfigureAwait(false);
                try
                {
                    await EnsureSuccess(response).ConfigureAwait(false);
                    return response;
                }
                catch
                {
                    response.Dispose();
                    throw;
                }
            }
        }

        private static HttpRequestMessage CreateRequest(HttpMethod method, string address, string apiKey)
        {
            var request = new HttpRequestMessage(method, address);
            request.Headers.TryAddWithoutValidation("xi-api-key", apiKey);
            request.Headers.TryAddWithoutValidation("User-Agent", "Dostepna Biblia Windows/1.1.5.3");
            return request;
        }

        private static async Task EnsureSuccess(HttpResponseMessage response)
        {
            if (response.IsSuccessStatusCode)
                return;
            int status = (int)response.StatusCode;
            string message = status == 401 ? "Klucz API ElevenLabs jest nieprawidłowy albo wygasł." :
                status == 403 ? "Klucz API ElevenLabs nie ma dostępu do głosów lub syntezy mowy." :
                status == 402 ? "Na koncie ElevenLabs zabrakło dostępnych środków lub kredytów." :
                status == 429 ? "ElevenLabs chwilowo ograniczył liczbę żądań. Spróbuj ponownie za chwilę." :
                "ElevenLabs nie przygotował nagrania.";
            await response.Content.ReadAsStringAsync().ConfigureAwait(false);
            throw new ElevenLabsException(message);
        }
    }

    private static string SanitizeSpeechText(string text)
    {
        string sanitized = Regex.Replace(text, @"(?i)\b(?:https?://|www\.)\S+", " ");
        foreach (char ignored in new[] { '*', '_', '`', '#', '†', '‡', '•', '▪', '■', '●' })
            sanitized = sanitized.Replace(ignored, ' ');
        sanitized = Regex.Replace(sanitized, @"[ \t]+", " ");
        sanitized = Regex.Replace(sanitized, @"[ \t]*\r?\n[ \t]*", "\n");
        return Regex.Replace(sanitized, @"\n{3,}", "\n\n").Trim();
    }

    private static List<string> SplitSpeechText(string text)
    {
        const int maximum = 10000;
        var chunks = new List<string>();
        char[] breaks = { '\n', '.', '!', '?', ';', ':', ' ' };
        int position = 0;
        while (position < text.Length)
        {
            while (position < text.Length && char.IsWhiteSpace(text[position]))
                position++;
            if (position >= text.Length)
                break;
            int end = Math.Min(position + maximum, text.Length);
            if (end < text.Length)
            {
                int found = text.LastIndexOfAny(breaks, end - 1, end - position);
                if (found >= position + maximum / 2)
                    end = found + 1;
            }
            string chunk = text.Substring(position, end - position).Trim();
            if (chunk.Length != 0)
                chunks.Add(chunk);
            position = end;
        }
        return chunks;
    }

    private static string WithoutVerseNumbers(string text)
    {
        string[] lines = text.Replace("\r\n", "\n").Split('\n');
        for (int index = 1; index < lines.Length; index++)
            lines[index] = Regex.Replace(lines[index], @"^(?:\d{1,3}[ \t]+)+(?=\S)", "");
        return string.Join("\r\n", lines);
    }

    private sealed class SleepTimerDialog : Form
    {
        private static readonly int[] Presets = { 15, 30, 45, 60, 90, 120 };
        private readonly ComboBox duration = SelectionList("Wstrzymaj odtwarzanie po");
        private readonly TextBox custom = new TextBox { AccessibleName = "Własna liczba minut" };

        internal int Minutes { get; private set; }

        internal SleepTimerDialog(int currentMinutes)
        {
            Text = "Wyłącznik czasowy";
            FormBorderStyle = FormBorderStyle.FixedDialog;
            StartPosition = FormStartPosition.CenterParent;
            ShowInTaskbar = MinimizeBox = MaximizeBox = false;
            AutoSize = true;
            AutoSizeMode = AutoSizeMode.GrowAndShrink;
            var fields = new FlowLayoutPanel {
                AutoSize = true, FlowDirection = FlowDirection.TopDown, WrapContents = false,
                Padding = new Padding(12)
            };
            AddField(fields, "Wstrzymaj odtwarzanie po", duration, 260);
            AddField(fields, "Własna liczba minut", custom, 260);
            duration.Items.AddRange(new object[] {
                "15 minut", "30 minut", "45 minut", "Godzina", "Półtorej godziny",
                "Dwie godziny", "Inna liczba minut"
            });
            duration.SelectedIndexChanged += delegate {
                custom.Enabled = duration.SelectedIndex == Presets.Length;
            };
            int index = Array.IndexOf(Presets, currentMinutes);
            if (currentMinutes > 0 && index < 0)
                custom.Text = currentMinutes.ToString(Polish);
            duration.SelectedIndex = currentMinutes == 0 ? 0 : index < 0 ? Presets.Length : index;

            var apply = new Button { AutoSize = true, Text = currentMinutes == 0 ? "Włącz" : "Ustaw od nowa" };
            var off = new Button { AutoSize = true, Text = "Wyłącz odliczanie", Visible = currentMinutes > 0,
                DialogResult = DialogResult.No };
            var cancel = new Button { AutoSize = true, Text = "Anuluj", DialogResult = DialogResult.Cancel };
            var actions = new FlowLayoutPanel { AutoSize = true, WrapContents = false, TabIndex = 2 };
            actions.Controls.AddRange(new Control[] { apply, off, cancel });
            fields.Controls.Add(actions);
            Controls.Add(fields);
            AcceptButton = apply;
            CancelButton = cancel;
            apply.Click += delegate {
                int minutes;
                if (!custom.Enabled)
                    minutes = Presets[duration.SelectedIndex];
                else if (!int.TryParse(custom.Text.Trim(), NumberStyles.None, Polish, out minutes) || minutes < 1)
                {
                    MessageBox.Show(this, "Wpisz dodatnią, całkowitą liczbę minut.", Text,
                        MessageBoxButtons.OK, MessageBoxIcon.Information);
                    custom.Focus();
                    custom.SelectAll();
                    return;
                }
                Minutes = minutes;
                DialogResult = DialogResult.OK;
            };
            Shown += delegate { duration.Focus(); };
        }
    }

    private sealed class ReadingBookmark
    {
        public string Text { get; set; }
        public string Title { get; set; }
        public string BookCode { get; set; }
        public int Chapter { get; set; }
        public int[] Chapters { get; set; }
        public long DateTicks { get; set; }
        public int PartIndex { get; set; }
        public bool SkipVerseNumbers { get; set; }
        public string Engine { get; set; }
        public string VoiceId { get; set; }
        public int Character { get; set; }
        public int Chunk { get; set; }
        public long AudioTicks { get; set; }

        internal string SpeechText()
        {
            return SkipVerseNumbers ? WithoutVerseNumbers(Text) : Text;
        }

        internal static ReadingBookmark Load(string path)
        {
            try
            {
                if (!File.Exists(path))
                    return null;
                var item = new JavaScriptSerializer().Deserialize<ReadingBookmark>(File.ReadAllText(path));
                if (item == null || string.IsNullOrWhiteSpace(item.Text) || string.IsNullOrWhiteSpace(item.Title)
                    || item.AudioTicks < 0 || item.Chunk < 0 || item.Character < 0 || item.Character >= item.Text.Length)
                    return null;
                if (item.BookCode == null)
                {
                    int year = new DateTime(item.DateTicks).Year;
                    if (year < 2000 || year > DateTime.Today.Year + 1 || !Enum.IsDefined(typeof(Part), item.PartIndex))
                        return null;
                }
                else if (!BibleBooks.Any(b => b.Code == item.BookCode) || item.Chapters == null ||
                    item.Chapters.Length == 0 || (item.Chapter != -1 && !item.Chapters.Contains(item.Chapter)))
                    return null;
                return item;
            }
            catch (Exception) { return null; }
        }

        internal void Save(string path)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            string temporary = path + ".tmp";
            File.WriteAllText(temporary, new JavaScriptSerializer().Serialize(this), new UTF8Encoding(false));
            if (File.Exists(path))
                File.Replace(temporary, path, null);
            else
                File.Move(temporary, path);
        }
    }

    private sealed class SpeechController : IDisposable
    {
        private readonly Control ui;
        private readonly SpeechSettings settings;
        private readonly ElevenLabsClient elevenLabs = new ElevenLabsClient();
        private readonly System.Windows.Forms.Timer sleepTimer = new System.Windows.Forms.Timer { Interval = 1000 };
        private readonly System.Diagnostics.Stopwatch elapsed = new System.Diagnostics.Stopwatch();
        private int sleepMinutes;
        private string stopTime;
        internal int SleepExpirations { get; private set; }
        private SpeechSynthesizer synthesizer;
        private object sapi4;
        private System.Windows.Forms.Timer sapi4Timer;
        private System.Windows.Media.MediaPlayer media;
        private CancellationTokenSource cancellation;
        private List<string> chunks;
        private string sessionFolder;
        private Task<string> prefetchedChunk;
        private int prefetchedIndex = -1;
        private TcpListener elevenStreamListener;
        private Task elevenStreamTask;
        private int currentChunk;
        private int generation;
        private bool mediaReady;
        private bool pauseWhenReady;
        private string currentText;
        private readonly string bookmarkPath = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Dostępna Biblia", "ostatnie-czytanie.json");
        private ReadingBookmark reading;
        private int character;
        private int sapi4End;
        private TimeSpan seekPosition;
        internal ReadingBookmark SavedReading { get; private set; }

        internal object ActiveOwner { get; private set; }
        internal SpeechPlaybackState State { get; private set; }
        internal event EventHandler StateChanged;

        internal SpeechController(Control ui, SpeechSettings settings)
        {
            this.ui = ui;
            this.settings = settings;
            SavedReading = ReadingBookmark.Load(bookmarkPath);
            sleepTimer.Tick += delegate {
                if (sleepMinutes > 0 && elapsed.Elapsed >= TimeSpan.FromMinutes(sleepMinutes))
                {
                    // Nie uruchamiaj lektora po zakończeniu trwającego jeszcze pobierania tekstu.
                    SleepExpirations++;
                    SetSleepTimer(0);
                    if (State == SpeechPlaybackState.Playing || State == SpeechPlaybackState.Preparing)
                        Pause();
                }
            };
        }

        private void SetSleepTimer(int minutes)
        {
            sleepTimer.Stop();
            elapsed.Reset();
            sleepMinutes = minutes;
            if (minutes > 0)
            {
                stopTime = DateTime.Now.AddMinutes(minutes).ToString(minutes >= 1440 ? "d MMMM yyyy HH:mm" : "HH:mm", Polish);
                elapsed.Start();
                sleepTimer.Start();
            }
            RaiseStateChanged();
        }

        internal Button CreateSleepTimerButton()
        {
            var button = new Button { AutoSize = true };
            EventHandler update = delegate {
                button.Text = "Wyłącznik czasowy" + (sleepMinutes > 0 ? " do " + stopTime : "");
                button.AccessibleName = button.Text;
            };
            update(this, EventArgs.Empty);
            StateChanged += update;
            button.Disposed += delegate { StateChanged -= update; };
            button.Click += delegate {
                using (var dialog = new SleepTimerDialog(sleepMinutes) { Font = button.Font })
                {
                    DialogResult result = dialog.ShowDialog(button.FindForm());
                    if (result == DialogResult.OK)
                        SetSleepTimer(dialog.Minutes);
                    else if (result == DialogResult.No)
                        SetSleepTimer(0);
                }
            };
            return button;
        }

        private string AudioVoiceId
        {
            get
            {
                if (settings.Engine == "elevenlabs")
                    return settings.ElevenVoiceId;
                return settings.Engine == "core" ? settings.CoreVoiceId : null;
            }
        }

        internal bool CanRestore(ReadingBookmark item)
        {
            return item.Engine == settings.Engine && item.VoiceId == AudioVoiceId;
        }

        private void RememberPosition()
        {
            if (reading == null)
                return;
            try
            {
                reading.Character = character;
                if (sapi4 != null)
                {
                    int offset = Sapi4.WordPosition(sapi4);
                    if (offset > 0 && offset < sapi4End - character)
                        reading.Character += offset;
                }
                reading.Chunk = currentChunk;
                reading.AudioTicks = media != null && mediaReady ? media.Position.Ticks : seekPosition.Ticks;
                reading.Save(bookmarkPath);
                SavedReading = reading;
            }
            catch (Exception)
            {
                MessageBox.Show(ui.FindForm(), "Nie udało się zapisać miejsca czytania na dysku.",
                    "Dostępna Biblia", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        internal void Toggle(object owner, string text, ReadingBookmark item = null)
        {
            string cleaned = SanitizeSpeechText(text);
            if (cleaned.Length == 0)
                return;
            if (ActiveOwner == owner && currentText == cleaned)
            {
                if (State == SpeechPlaybackState.Playing || State == SpeechPlaybackState.Preparing)
                {
                    Pause();
                    return;
                }
                if (State == SpeechPlaybackState.Paused)
                {
                    Resume();
                    return;
                }
            }
            StopInternal();
            ActiveOwner = owner;
            currentText = cleaned;
            reading = item;
            if (reading != null)
            {
                reading.Engine = settings.Engine;
                reading.VoiceId = AudioVoiceId;
            }
            character = item == null || item.Character >= cleaned.Length ? 0 : item.Character;
            currentChunk = item == null ? 0 : item.Chunk;
            seekPosition = item == null ? TimeSpan.Zero : TimeSpan.FromTicks(item.AudioTicks);
            if (settings.Engine == "elevenlabs")
                StartElevenLabs(cleaned);
            else if (settings.Engine == "core")
                StartCore(cleaned);
            else if (settings.Engine == "sapi4")
                StartSapi4();
            else
                StartSapi5(cleaned.Substring(character));
        }

        internal void Stop()
        {
            StopInternal();
        }

        internal void StopIfOwner(object owner, bool forget = false)
        {
            if (ActiveOwner == owner)
                StopInternal(forget);
        }

        private void StartSapi5(string text)
        {
            try
            {
                var speech = new SpeechSynthesizer();
                if (!string.IsNullOrWhiteSpace(settings.SystemVoice))
                {
                    try { speech.SelectVoice(settings.SystemVoice); }
                    catch (ArgumentException) { }
                }
                speech.Rate = Math.Max(-10, Math.Min(10,
                    (int)Math.Round((settings.RatePercent - 100) / 10.0)));
                speech.Volume = settings.VolumePercent;
                speech.SetOutputToDefaultAudioDevice();
                int currentGeneration = generation;
                int start = character;
                speech.SpeakProgress += delegate(object sender, SpeakProgressEventArgs args) {
                    OnUi(delegate {
                        if (currentGeneration == generation && synthesizer == speech &&
                            args.CharacterPosition >= 0 && args.CharacterPosition < text.Length)
                            character = start + args.CharacterPosition;
                    });
                };
                speech.SpeakCompleted += delegate(object sender, SpeakCompletedEventArgs args) {
                    OnUi(delegate {
                        if (currentGeneration != generation || synthesizer != speech)
                            return;
                        if (args.Error != null)
                            Fail("Nie udało się uruchomić systemowej syntezy mowy.");
                        else if (!args.Cancelled)
                            StopInternal(true);
                    });
                };
                synthesizer = speech;
                SetState(SpeechPlaybackState.Playing);
                speech.SpeakAsync(text);
            }
            catch (Exception)
            {
                Fail("Nie udało się uruchomić systemowej syntezy mowy.");
            }
        }

        private async void StartCore(string text)
        {
            cancellation = new CancellationTokenSource();
            CancellationToken token = cancellation.Token;
            int currentGeneration = generation;
            SetState(SpeechPlaybackState.Preparing);
            try
            {
                string file = CoreFile(text, settings.CoreVoiceId);
                if (!File.Exists(file) || new FileInfo(file).Length == 0)
                {
                    Directory.CreateDirectory(Path.GetDirectoryName(file));
                    string temporary = file + ".tmp";
                    if (File.Exists(temporary))
                        File.Delete(temporary);
                    using (var speech = new Windows.Media.SpeechSynthesis.SpeechSynthesizer())
                    {
                        Windows.Media.SpeechSynthesis.VoiceInformation selected = null;
                        foreach (Windows.Media.SpeechSynthesis.VoiceInformation voice in
                            Windows.Media.SpeechSynthesis.SpeechSynthesizer.AllVoices)
                        {
                            if (voice.Id == settings.CoreVoiceId)
                            {
                                selected = voice;
                                break;
                            }
                        }
                        if (selected != null)
                            speech.Voice = selected;
                        using (Windows.Media.SpeechSynthesis.SpeechSynthesisStream audio =
                            await speech.SynthesizeTextToStreamAsync(text).AsTask(token))
                        using (Stream input = audio.AsStreamForRead())
                        using (var output = new FileStream(temporary, FileMode.Create, FileAccess.Write,
                            FileShare.None, 81920, true))
                            await input.CopyToAsync(output, 81920, token);
                    }
                    token.ThrowIfCancellationRequested();
                    if (File.Exists(file))
                        File.Delete(temporary);
                    else
                        File.Move(temporary, file);
                }
                if (currentGeneration != generation || token.IsCancellationRequested)
                    return;
                OpenCoreMedia(file, currentGeneration);
            }
            catch (OperationCanceledException)
            {
            }
            catch (Exception)
            {
                if (currentGeneration == generation)
                    Fail("Nie udało się uruchomić syntezy Core Voice.");
            }
        }

        private string CoreFile(string text, string voiceId)
        {
            byte[] bytes = Encoding.UTF8.GetBytes((voiceId ?? "") + "\0" + text);
            byte[] hash;
            using (SHA256 sha = SHA256.Create())
                hash = sha.ComputeHash(bytes);
            var name = new StringBuilder(hash.Length * 2);
            foreach (byte value in hash)
                name.Append(value.ToString("x2", CultureInfo.InvariantCulture));
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Dostępna Biblia", "CoreVoice", name + ".wav");
        }

        private void OpenCoreMedia(string file, int currentGeneration)
        {
            CloseMedia();
            var player = new System.Windows.Media.MediaPlayer();
            media = player;
            mediaReady = false;
            player.MediaOpened += delegate {
                OnUi(delegate {
                    if (currentGeneration != generation || media != player)
                        return;
                    mediaReady = true;
                    player.SpeedRatio = settings.RatePercent / 100.0;
                    player.Volume = settings.VolumePercent / 100.0;
                    RestoreAudioPosition(player);
                    if (pauseWhenReady)
                        SetState(SpeechPlaybackState.Paused);
                    else
                    {
                        player.Play();
                        SetState(SpeechPlaybackState.Playing);
                    }
                });
            };
            player.MediaEnded += delegate {
                OnUi(delegate {
                    if (currentGeneration == generation && media == player)
                        StopInternal(true);
                });
            };
            player.MediaFailed += delegate {
                OnUi(delegate {
                    if (currentGeneration == generation && media == player)
                        Fail("Nie udało się odtworzyć syntezy Core Voice.");
                });
            };
            player.Open(new Uri(file, UriKind.Absolute));
        }

        private void SpeakSapi4Fragment()
        {
            // Krótkie fragmenty pozwalają wrócić do tekstu również bez LastWordPosition.
            sapi4End = Math.Min(currentText.Length, character + 180);
            if (sapi4End < currentText.Length)
            {
                int boundary = currentText.LastIndexOfAny(new[] { '.', '?', '!', '\n' }, sapi4End - 1, 150);
                if (boundary < 0)
                    boundary = currentText.LastIndexOf(' ', sapi4End - 1, 150);
                if (boundary >= 0)
                    sapi4End = boundary + 1;
            }
            Sapi4.Speak(sapi4, currentText.Substring(character, sapi4End - character));
        }

        private void StartSapi4()
        {
            try
            {
                sapi4 = Sapi4.Create();
                Sapi4.Select(sapi4, settings);
                Sapi4.SetRate(sapi4, settings.RatePercent);
                Sapi4.SetVolume(sapi4, settings.VolumePercent);
                Sapi4.EnableWordPositions(sapi4);
                SpeakSapi4Fragment();
                SetState(SpeechPlaybackState.Playing);
                sapi4Timer = new System.Windows.Forms.Timer { Interval = 100 };
                sapi4Timer.Tick += delegate {
                    if (Sapi4.IsSpeaking(sapi4) != false)
                        return;
                    character = sapi4End;
                    while (character < currentText.Length && char.IsWhiteSpace(currentText[character]))
                        character++;
                    if (character == currentText.Length)
                        StopInternal(true);
                    else
                    {
                        try { SpeakSapi4Fragment(); }
                        catch (Exception) { Fail("Nie udało się kontynuować czytania SAPI 4."); }
                    }
                };
                sapi4Timer.Start();
            }
            catch (InvalidOperationException error)
            {
                Fail(error.Message);
            }
            catch (Exception)
            {
                Fail("Nie udało się uruchomić syntezy SAPI 4.");
            }
        }

        private void StartElevenLabs(string text)
        {
            string apiKey = settings.GetApiKey();
            if (string.IsNullOrWhiteSpace(apiKey) || string.IsNullOrWhiteSpace(settings.ElevenVoiceId))
            {
                Fail("Ustaw klucz API i głos ElevenLabs w Ustawieniach.");
                return;
            }
            chunks = SplitSpeechText(text);
            if (currentChunk >= chunks.Count)
            {
                Fail("Nie udało się odnaleźć fragmentu nagrania ElevenLabs.");
                return;
            }
            sessionFolder = SessionFolder(text, settings.ElevenVoiceId);
            try { Directory.CreateDirectory(sessionFolder); }
            catch (Exception)
            {
                Fail("Nie udało się otworzyć folderu z nagraniami ElevenLabs.");
                return;
            }
            cancellation = new CancellationTokenSource();
            pauseWhenReady = false;
            SetState(SpeechPlaybackState.Preparing);
            PlayChunk(currentChunk, generation, apiKey);
        }

        private async void PlayChunk(int index, int currentGeneration, string apiKey)
        {
            currentChunk = index;
            try
            {
                Task<string> task;
                // Strumienia HTTP nie można przewinąć. Przy wznawianiu otwórz pełny plik.
                if (seekPosition > TimeSpan.Zero)
                    task = EnsureChunk(index, apiKey, cancellation.Token);
                else if (prefetchedIndex == index && prefetchedChunk != null)
                {
                    task = prefetchedChunk;
                    prefetchedChunk = null;
                    prefetchedIndex = -1;
                }
                else
                {
                    string cached = ChunkFile(index);
                    if (!File.Exists(cached) || new FileInfo(cached).Length == 0)
                    {
                        StartStreamingChunk(index, currentGeneration, apiKey);
                        return;
                    }
                    task = Task.FromResult(cached);
                }
                string file = await task;
                if (currentGeneration != generation || cancellation == null || cancellation.IsCancellationRequested)
                    return;
                OpenMedia(file, currentGeneration, apiKey);
            }
            catch (OperationCanceledException)
            {
            }
            catch (ElevenLabsException error)
            {
                if (currentGeneration == generation)
                    Fail(error.Message);
            }
            catch (Exception)
            {
                if (currentGeneration == generation)
                    Fail("Nie udało się połączyć z ElevenLabs lub przygotować nagrania.");
            }
        }

        private void StartStreamingChunk(int index, int currentGeneration, string apiKey)
        {
            StopElevenStreamServer();
            var listener = new TcpListener(IPAddress.Loopback, 0);
            listener.Start(1);
            elevenStreamListener = listener;
            int port = ((IPEndPoint)listener.LocalEndpoint).Port;
            CancellationToken token = cancellation.Token;
            elevenStreamTask = ServeStreamingChunk(
                listener, index, currentGeneration, apiKey, token);
            elevenStreamTask.ContinueWith(delegate(Task task) {
                var ignored = task.Exception;
            }, TaskContinuationOptions.OnlyOnFaulted);
            OpenMedia(new Uri("http://127.0.0.1:" +
                port.ToString(CultureInfo.InvariantCulture) + "/audio.mp3"), currentGeneration, apiKey);
        }

        private async Task ServeStreamingChunk(TcpListener listener, int index,
            int currentGeneration, string apiKey, CancellationToken token)
        {
            string target = ChunkFile(index);
            string temporary = target + ".tmp";
            try
            {
                using (TcpClient client = await listener.AcceptTcpClientAsync().ConfigureAwait(false))
                using (NetworkStream network = client.GetStream())
                {
                    await ReadLocalRequest(network, token).ConfigureAwait(false);
                    using (HttpResponseMessage response = await elevenLabs.OpenSpeech(
                        apiKey, settings.ElevenVoiceId, chunks[index], token).ConfigureAwait(false))
                    using (Stream input = await response.Content.ReadAsStreamAsync().ConfigureAwait(false))
                    {
                        byte[] header = Encoding.ASCII.GetBytes(
                            "HTTP/1.0 200 OK\r\nContent-Type: audio/mpeg\r\n" +
                            "Cache-Control: no-store\r\nConnection: close\r\n\r\n");
                        await network.WriteAsync(header, 0, header.Length, token).ConfigureAwait(false);
                        await network.FlushAsync(token).ConfigureAwait(false);
                        if (File.Exists(temporary))
                            File.Delete(temporary);
                        using (var file = new FileStream(temporary, FileMode.Create, FileAccess.Write,
                            FileShare.Read, 81920, true))
                        {
                            var buffer = new byte[16384];
                            int count;
                            while ((count = await input.ReadAsync(
                                buffer, 0, buffer.Length, token).ConfigureAwait(false)) > 0)
                            {
                                await network.WriteAsync(buffer, 0, count, token).ConfigureAwait(false);
                                await network.FlushAsync(token).ConfigureAwait(false);
                                await file.WriteAsync(buffer, 0, count, token).ConfigureAwait(false);
                            }
                        }
                    }
                }
                token.ThrowIfCancellationRequested();
                if (File.Exists(target))
                    File.Delete(temporary);
                else
                    File.Move(temporary, target);
            }
            catch (OperationCanceledException)
            {
                if (File.Exists(temporary))
                    File.Delete(temporary);
            }
            catch (ElevenLabsException error)
            {
                if (File.Exists(temporary))
                    File.Delete(temporary);
                if (currentGeneration == generation)
                    OnUi(delegate { Fail(error.Message); });
            }
            catch (Exception)
            {
                if (File.Exists(temporary))
                    File.Delete(temporary);
                if (currentGeneration == generation && !token.IsCancellationRequested)
                    OnUi(delegate { Fail("Nie udało się połączyć z ElevenLabs lub odtworzyć nagrania."); });
            }
            finally
            {
                try { listener.Stop(); }
                catch (Exception) { }
                if (elevenStreamListener == listener)
                    elevenStreamListener = null;
            }
        }

        private static async Task ReadLocalRequest(NetworkStream network, CancellationToken token)
        {
            var last = new byte[4];
            int matched = 0;
            var one = new byte[1];
            while (matched < 4)
            {
                int count = await network.ReadAsync(one, 0, 1, token).ConfigureAwait(false);
                if (count == 0)
                    throw new IOException("Odtwarzacz przerwał połączenie.");
                last[matched] = one[0];
                matched = matched == 0 && one[0] != '\r' ? 0 : matched + 1;
                if (matched == 2 && one[0] != '\n')
                    matched = one[0] == '\r' ? 1 : 0;
                else if (matched == 3 && one[0] != '\r')
                    matched = 0;
                else if (matched == 4 && one[0] != '\n')
                    matched = 0;
            }
        }

        private void RestoreAudioPosition(System.Windows.Media.MediaPlayer player)
        {
            if (seekPosition > TimeSpan.Zero)
            {
                player.Position = seekPosition;
                seekPosition = TimeSpan.Zero;
            }
        }

        private void OpenMedia(string file, int currentGeneration, string apiKey)
        {
            OpenMedia(new Uri(file, UriKind.Absolute), currentGeneration, apiKey);
        }

        private void OpenMedia(Uri source, int currentGeneration, string apiKey)
        {
            CloseMedia();
            var player = new System.Windows.Media.MediaPlayer();
            media = player;
            mediaReady = false;
            player.MediaOpened += delegate {
                OnUi(delegate {
                    if (currentGeneration != generation || media != player)
                        return;
                    mediaReady = true;
                    player.SpeedRatio = 1.0;
                    player.Volume = 1.0;
                    RestoreAudioPosition(player);
                    if (pauseWhenReady)
                        SetState(SpeechPlaybackState.Paused);
                    else
                    {
                        player.Play();
                        SetState(SpeechPlaybackState.Playing);
                    }
                    Prefetch(currentChunk + 1, currentGeneration, apiKey);
                });
            };
            player.MediaEnded += delegate {
                OnUi(delegate {
                    if (currentGeneration != generation || media != player)
                        return;
                    CloseMedia();
                    int next = currentChunk + 1;
                    if (chunks == null || next >= chunks.Count)
                        StopInternal(true);
                    else
                    {
                        SetState(pauseWhenReady ? SpeechPlaybackState.Paused : SpeechPlaybackState.Preparing);
                        PlayChunk(next, currentGeneration, apiKey);
                    }
                });
            };
            player.MediaFailed += delegate {
                OnUi(delegate {
                    if (currentGeneration == generation && media == player)
                        Fail("Nie udało się odtworzyć nagrania ElevenLabs.");
                });
            };
            player.Open(source);
        }

        private void Prefetch(int index, int currentGeneration, string apiKey)
        {
            if (chunks == null || index >= chunks.Count || cancellation == null ||
                cancellation.IsCancellationRequested || currentGeneration != generation)
                return;
            prefetchedIndex = index;
            prefetchedChunk = EnsureChunk(index, apiKey, cancellation.Token);
            prefetchedChunk.ContinueWith(delegate(Task<string> task) {
                var ignored = task.Exception;
            }, TaskContinuationOptions.OnlyOnFaulted);
        }

        private async Task<string> EnsureChunk(int index, string apiKey, CancellationToken token)
        {
            string target = ChunkFile(index);
            if (File.Exists(target) && new FileInfo(target).Length > 0)
                return target;
            string temporary = target + ".tmp";
            try
            {
                if (File.Exists(temporary))
                    File.Delete(temporary);
                await elevenLabs.DownloadSpeech(
                    apiKey, settings.ElevenVoiceId, chunks[index], temporary, token).ConfigureAwait(false);
                token.ThrowIfCancellationRequested();
                if (File.Exists(target))
                    File.Delete(temporary);
                else
                    File.Move(temporary, target);
                return target;
            }
            catch
            {
                if (File.Exists(temporary))
                    File.Delete(temporary);
                throw;
            }
        }

        private string ChunkFile(int index)
        {
            return Path.Combine(sessionFolder,
                "chunk-" + index.ToString("D4", CultureInfo.InvariantCulture) + ".mp3");
        }

        private string SessionFolder(string text, string voiceId)
        {
            byte[] bytes = Encoding.UTF8.GetBytes(ElevenLabsClient.Model + "\0" + voiceId + "\0" + text);
            byte[] hash;
            using (SHA256 sha = SHA256.Create())
                hash = sha.ComputeHash(bytes);
            var name = new StringBuilder(hash.Length * 2);
            foreach (byte value in hash)
                name.Append(value.ToString("x2", CultureInfo.InvariantCulture));
            return Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Dostępna Biblia", "ElevenLabs", name.ToString());
        }

        private void Pause()
        {
            try
            {
                if (synthesizer != null && synthesizer.State != SynthesizerState.Paused)
                    synthesizer.Pause();
                if (sapi4 != null)
                {
                    // W czasie pauzy brak mowy nie oznacza końca tekstu.
                    sapi4Timer.Stop();
                    Sapi4.Pause(sapi4);
                }
                if (media != null && mediaReady)
                    media.Pause();
                pauseWhenReady = true;
                SetState(SpeechPlaybackState.Paused);
                RememberPosition();
            }
            catch (Exception)
            {
                Fail("Nie udało się wstrzymać odtwarzania.");
            }
        }

        private void Resume()
        {
            try
            {
                pauseWhenReady = false;
                if (synthesizer != null && synthesizer.State == SynthesizerState.Paused)
                {
                    synthesizer.Resume();
                    SetState(SpeechPlaybackState.Playing);
                }
                else if (sapi4 != null)
                {
                    Sapi4.Resume(sapi4);
                    sapi4Timer.Start();
                    SetState(SpeechPlaybackState.Playing);
                }
                else if (media != null && mediaReady)
                {
                    media.Play();
                    SetState(SpeechPlaybackState.Playing);
                }
                else
                    SetState(SpeechPlaybackState.Preparing);
            }
            catch (Exception)
            {
                Fail("Nie udało się wznowić odtwarzania.");
            }
        }

        private void StopInternal(bool forget = false)
        {
            if (forget && reading != null && SavedReading == reading)
            {
                try
                {
                    File.Delete(bookmarkPath);
                    SavedReading = null;
                }
                catch (Exception)
                {
                    MessageBox.Show(ui.FindForm(), "Nie udało się usunąć zapisanego miejsca czytania.",
                        "Dostępna Biblia", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                }
            }
            reading = null;
            bool notify = ActiveOwner != null || State != SpeechPlaybackState.Idle;
            generation++;
            if (cancellation != null)
            {
                cancellation.Cancel();
                cancellation.Dispose();
                cancellation = null;
            }
            StopElevenStreamServer();
            if (synthesizer != null)
            {
                try { synthesizer.SpeakAsyncCancelAll(); }
                catch (Exception) { }
                synthesizer.Dispose();
                synthesizer = null;
            }
            if (sapi4Timer != null)
            {
                sapi4Timer.Stop();
                sapi4Timer.Dispose();
                sapi4Timer = null;
            }
            if (sapi4 != null)
            {
                try { Sapi4.Stop(sapi4); }
                catch (Exception) { }
                Sapi4.Release(sapi4);
                sapi4 = null;
            }
            CloseMedia();
            chunks = null;
            prefetchedChunk = null;
            prefetchedIndex = -1;
            sessionFolder = null;
            currentText = null;
            ActiveOwner = null;
            pauseWhenReady = false;
            State = SpeechPlaybackState.Idle;
            if (notify)
                RaiseStateChanged();
        }

        private void CloseMedia()
        {
            if (media != null)
            {
                try { media.Stop(); }
                catch (Exception) { }
                media.Close();
                media = null;
            }
            mediaReady = false;
        }

        private void StopElevenStreamServer()
        {
            if (elevenStreamListener != null)
            {
                try { elevenStreamListener.Stop(); }
                catch (Exception) { }
                elevenStreamListener = null;
            }
            elevenStreamTask = null;
        }

        private void Fail(string message)
        {
            StopInternal();
            MessageBox.Show(ui.FindForm(), message, "Dostępna Biblia",
                MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        private void SetState(SpeechPlaybackState state)
        {
            if (State == state)
                return;
            State = state;
            RaiseStateChanged();
        }

        private void RaiseStateChanged()
        {
            EventHandler handler = StateChanged;
            if (handler != null)
                handler(this, EventArgs.Empty);
        }

        private void OnUi(Action action)
        {
            if (ui.IsDisposed)
                return;
            if (ui.InvokeRequired)
                ui.BeginInvoke(action);
            else
                action();
        }

        public void Dispose()
        {
            sleepTimer.Dispose();
            if (State == SpeechPlaybackState.Playing || State == SpeechPlaybackState.Preparing)
                RememberPosition();
            StopInternal();
        }
    }

    internal sealed class BibleBook
    {
        internal readonly string Code;
        internal readonly string Name;
        internal readonly bool NewTestament;

        internal BibleBook(string code, string name, bool newTestament)
        {
            Code = code;
            Name = name;
            NewTestament = newTestament;
        }

        public override string ToString() { return Name; }
    }

    internal static readonly BibleBook[] BibleBooks = {
        new BibleBook("Rdz", "Księga Rodzaju", false),
        new BibleBook("Wj", "Księga Wyjścia", false),
        new BibleBook("Kpl", "Księga Kapłańska", false),
        new BibleBook("Lb", "Księga Liczb", false),
        new BibleBook("Pwt", "Księga Powtórzonego Prawa", false),
        new BibleBook("Joz", "Księga Jozuego", false),
        new BibleBook("Sdz", "Księga Sędziów", false),
        new BibleBook("Rt", "Księga Rut", false),
        new BibleBook("1-Sm", "1 Księga Samuela", false),
        new BibleBook("2-Sm", "2 Księga Samuela", false),
        new BibleBook("1-Krl", "1 Księga Królewska", false),
        new BibleBook("2-Krl", "2 Księga Królewska", false),
        new BibleBook("1-Krn", "1 Księga Kronik", false),
        new BibleBook("2-Krn", "2 Księga Kronik", false),
        new BibleBook("Ezd", "Księga Ezdrasza", false),
        new BibleBook("Ne", "Księga Nehemiasza", false),
        new BibleBook("Tb", "Księga Tobiasza", false),
        new BibleBook("Jdt", "Księga Judyty", false),
        new BibleBook("Est", "Księga Estery", false),
        new BibleBook("1-Mch", "1 Księga Machabejska", false),
        new BibleBook("2-Mch", "2 Księga Machabejska", false),
        new BibleBook("Hi", "Księga Hioba", false),
        new BibleBook("Ps", "Księga Psalmów", false),
        new BibleBook("Prz", "Księga Przysłów", false),
        new BibleBook("Koh", "Księga Koheleta (Eklezjastes)", false),
        new BibleBook("Pnp", "Księga Pieśni nad pieśniami", false),
        new BibleBook("Mdr", "Księga Mądrości", false),
        new BibleBook("Syr", "Mądrość Syracha (Eklezjastyk)", false),
        new BibleBook("Iz", "Księga Izajasza", false),
        new BibleBook("Jer", "Księga Jeremiasza", false),
        new BibleBook("Lm", "Lamentacje", false),
        new BibleBook("Ba", "Księga Barucha", false),
        new BibleBook("Ez", "Księga Ezechiela", false),
        new BibleBook("Dn", "Księga Daniela", false),
        new BibleBook("Oz", "Księga Ozeasza", false),
        new BibleBook("Jl", "Księga Joela", false),
        new BibleBook("Am", "Księga Amosa", false),
        new BibleBook("Ab", "Księga Abdiasza", false),
        new BibleBook("Jon", "Księga Jonasza", false),
        new BibleBook("Mi", "Księga Micheasza", false),
        new BibleBook("Na", "Księga Nahuma", false),
        new BibleBook("Ha", "Księga Habakuka", false),
        new BibleBook("So", "Księga Sofoniasza", false),
        new BibleBook("Ag", "Księga Aggeusza", false),
        new BibleBook("Za", "Księga Zachariasza", false),
        new BibleBook("Ml", "Księga Malachiasza", false),
        new BibleBook("Mt", "Ewangelia wg św. Mateusza", true),
        new BibleBook("Mk", "Ewangelia wg św. Marka", true),
        new BibleBook("Lk", "Ewangelia wg św. Łukasza", true),
        new BibleBook("J", "Ewangelia wg św. Jana", true),
        new BibleBook("Dz", "Dzieje Apostolskie", true),
        new BibleBook("Rz", "List św. Pawła Ap. do Rzymian", true),
        new BibleBook("1-Kor", "1 List św. Pawła Ap. do Koryntian", true),
        new BibleBook("2-Kor", "2 List św. Pawła Ap. do Koryntian", true),
        new BibleBook("Gal", "List św. Pawła Ap. do Galatów", true),
        new BibleBook("Ef", "List św. Pawła Ap. do Efezjan", true),
        new BibleBook("Flp", "List św. Pawła Ap. do Filipian", true),
        new BibleBook("Kol", "List św. Pawła Ap. do Kolosan", true),
        new BibleBook("1-Tes", "1 List św. Pawła Ap. do Tesaloniczan", true),
        new BibleBook("2-Tes", "2 List św. Pawła Ap. do Tesaloniczan", true),
        new BibleBook("1-Tym", "1 List św. Pawła Ap. do Tymoteusza", true),
        new BibleBook("2-Tym", "2 List św. Pawła Ap. do Tymoteusza", true),
        new BibleBook("Tyt", "List św. Pawła Ap. do Tytusa", true),
        new BibleBook("Flm", "List św. Pawła Ap. do Filemona", true),
        new BibleBook("Hbr", "List do Hebrajczyków", true),
        new BibleBook("Jk", "List św. Jakuba Ap.", true),
        new BibleBook("1P", "1 List św. Piotra Ap.", true),
        new BibleBook("2P", "2 List św. Piotra Ap.", true),
        new BibleBook("1-J", "1 List św. Jana Ap.", true),
        new BibleBook("2-J", "2 List św. Jana Ap.", true),
        new BibleBook("3-J", "3 List św. Jana Ap.", true),
        new BibleBook("Jud", "List Judy", true),
        new BibleBook("Ap", "Apokalipsa św. Jana", true),
    };

    private static Uri BibleUrl(BibleBook book, int chapter)
    {
        return new Uri(Site, "czytaj/" + book.Code + "/" + chapter.ToString(CultureInfo.InvariantCulture) + "/");
    }

    internal static async Task<int[]> ReadChapterNumbers(BibleBook book)
    {
        string html = await Http.GetStringAsync(BibleUrl(book, 1)).ConfigureAwait(false);
        var selector = Regex.Match(html,
            @"(?is)<div class=""chapter-selector"">\s*((?:<div>\s*<a\b[^>]*>\s*\d+\s*</a>\s*</div>\s*)+)</div>");
        if (!selector.Success)
            throw new FormatException("Nie udało się odczytać listy rozdziałów z TwojaBiblia.pl.");

        var numbers = new List<int>();
        foreach (Match link in Regex.Matches(selector.Groups[1].Value, @">\s*(\d+)\s*</a>"))
        {
            int number = int.Parse(link.Groups[1].Value, CultureInfo.InvariantCulture);
            numbers.Add(number);
        }
        // For one-chapter books the site combines the introduction and the text on /0.
        if (numbers.Count == 1 && numbers[0] == 0)
            numbers.Add(1);
        // The source includes Genesis 50 at the end of its Genesis 49 page.
        if (book.Code == "Rdz" && numbers[numbers.Count - 1] == 49)
            numbers.Add(50);
        return numbers.ToArray();
    }

    internal static async Task<string> ReadChapter(BibleBook book, int chapter)
    {
        bool sharedJohnIntroduction = chapter == 0 && (book.Code == "2-J" || book.Code == "3-J");
        var sourceBook = sharedJohnIntroduction ? Array.Find(BibleBooks, item => item.Code == "1-J") : book;
        bool combined = sourceBook.Code == "Ab" || sourceBook.Code == "Flm" || sourceBook.Code == "Jud" ||
            sourceBook.Code == "2-J" || sourceBook.Code == "3-J";
        int sourceChapter = combined ? 0 : book.Code == "Rdz" && chapter == 50 ? 49 : chapter;
        var url = BibleUrl(sourceBook, sourceChapter);
        string html = await Http.GetStringAsync(url).ConfigureAwait(false);
        string pattern = @"(?is)<p\b[^>]*\bdata-chapter=""" +
            sourceChapter.ToString(CultureInfo.InvariantCulture) + @"""[^>]*>.*?</p>";
        var paragraphs = new List<string>();
        bool inNextChapter = false;
        int bookHeadings = 0;
        int textHeading = book.Code == "2-J" || book.Code == "3-J" ? 1 : 2;
        foreach (Match paragraph in Regex.Matches(html, pattern))
        {
            string markup = RemoveFootnotes(paragraph.Value);
            if (Regex.IsMatch(markup, @"(?i)^<p\b[^>]*\bclass=""A5-KSIEGATYTUL"""))
            {
                bookHeadings++;
                if (combined && (chapter == 0 ? bookHeadings == textHeading : bookHeadings > textHeading))
                    break;
                continue;
            }
            if (combined && chapter > 0 && bookHeadings < textHeading)
                continue;
            if (book.Code == "Rdz" && sourceChapter == 49 && Regex.IsMatch(markup,
                @"(?is)^<p\b[^>]*class=""inicjal2znaki""[^>]*>\s*<span class=""num"">5</span>\s*<span class=""num"">0</span>\s*</p>$"))
            {
                inNextChapter = true;
                continue;
            }
            if (book.Code == "Rdz" && sourceChapter == 49 && inNextChapter != (chapter == 50))
                continue;
            if (Regex.IsMatch(markup, @"(?i)^<p\b[^>]*\bclass=""initial"""))
                continue;
            string text = ToPlainText(markup);
            if (text.Length != 0)
                paragraphs.Add(text);
        }
        if (paragraphs.Count == 0)
            throw new FormatException("TwojaBiblia.pl nie udostępnia tekstu tego rozdziału.");

        string heading = sharedJohnIntroduction ? "\r\n\r\nWspólny wstęp do Listów św. Jana." : "";
        return ChapterTitle(book, chapter) + heading + "\r\n\r\n" + string.Join("\r\n\r\n", paragraphs) +
            "\r\n\r\nŹródło: TwojaBiblia.pl. Biblia Tysiąclecia, wydanie V.\r\n" + url.AbsoluteUri;
    }

    internal static readonly string[] QuoteCategories = {
        "Losowo", "Zagrzewające do życia i pracy", "Kiedy jest mi smutno",
        "Na dobry dzień", "Kiedy brak mi sił"
    };

    internal static async Task<string> ReadQuote(string category)
    {
        string key = category == QuoteCategories[0] ? "0" : category;
        string encoded = Convert.ToBase64String(Encoding.UTF8.GetBytes(key));
        var url = new Uri(Site, "wp-json/tbapi/v1/get_quote/" + Uri.EscapeDataString(encoded));
        string json = await Http.GetStringAsync(url).ConfigureAwait(false);
        var response = new JavaScriptSerializer().Deserialize<QuoteResponse>(json);
        var quote = response == null ? null : response.body_response;
        if (response == null || response.status != 200 || quote == null ||
            string.IsNullOrWhiteSpace(quote.content) || string.IsNullOrWhiteSpace(quote.siglum) ||
            string.IsNullOrWhiteSpace(quote.book))
            throw new FormatException("TwojaBiblia.pl nie zwróciła cytatu. Spróbuj wylosować jeszcze raz.");

        return ToPlainText(quote.book) + " — " + ToPlainText(quote.siglum) + "\r\n\r\n" +
            quote.content.Trim() + "\r\n\r\nBiblia Tysiąclecia, wydanie V.";
    }

    private sealed class QuoteResponse
    {
        public int status { get; set; }
        public QuoteData body_response { get; set; }
    }

    private sealed class QuoteData
    {
        public string content { get; set; }
        public string siglum { get; set; }
        public string book { get; set; }
    }

    internal sealed class SearchPage
    {
        internal readonly List<string> Results = new List<string>();
        internal Uri Previous;
        internal Uri Next;
    }

    internal static async Task<SearchPage> SearchBible(string query, Uri page = null)
    {
        Uri url = page ?? new Uri(Site, "?s=" + Uri.EscapeDataString(query));
        string html = await Http.GetStringAsync(url).ConfigureAwait(false);
        if (!Regex.IsMatch(html, @"(?i)>\s*Wyniki wyszukiwania\s*</h[1-6]>"))
            throw new FormatException("Nie udało się odczytać strony wyników TwojaBiblia.pl.");

        var result = new SearchPage();
        var matches = Regex.Matches(html,
            @"(?is)<a\b[^>]*\bclass=""search-item""[^>]*>\s*<strong>(.*?)</strong>\s*<div\b[^>]*>(.*?)</div>\s*</a>");
        foreach (Match item in matches)
        {
            string reference = ToPlainText(item.Groups[1].Value);
            string text = ToPlainText(item.Groups[2].Value);
            if (reference.Length > 0 && text.Length > 0)
                result.Results.Add(reference + "\r\n" + text);
        }
        if (result.Results.Count == 0 && html.IndexOf("class=\"search-item\"", StringComparison.Ordinal) >= 0)
            throw new FormatException("Strona zmieniła układ wyników wyszukiwania.");

        result.Previous = SearchPageLink(html, "prev");
        result.Next = SearchPageLink(html, "next");
        return result;
    }

    private static Uri SearchPageLink(string html, string direction)
    {
        var link = Regex.Match(html, @"(?i)<a\s+class=""" + direction +
            @"\s+page-numbers""\s+href=""([^""]+)""");
        Uri url;
        if (link.Success && Uri.TryCreate(Site, WebUtility.HtmlDecode(link.Groups[1].Value), out url) &&
            url.Scheme == Site.Scheme && url.Host == Site.Host &&
            url.AbsolutePath.StartsWith("/szukaj/", StringComparison.Ordinal))
            return url;
        return null;
    }

    private static string RemoveFootnotes(string html)
    {
        var spans = new Regex(@"(?i)</?span\b[^>]*>");
        var text = new StringBuilder();
        int offset = 0;
        int depth = 0;
        int beginning = 0;
        foreach (Match span in spans.Matches(html))
        {
            if (depth == 0)
            {
                if (span.Value.IndexOf("class=\"footnote-trigger\"", StringComparison.OrdinalIgnoreCase) < 0)
                    continue;
                beginning = span.Index;
                depth = 1;
            }
            else
            {
                depth += span.Value[1] == '/' ? -1 : 1;
                if (depth == 0)
                {
                    text.Append(html, offset, beginning - offset);
                    offset = span.Index + span.Length;
                }
            }
        }
        return text.Append(html, offset, html.Length - offset).ToString();
    }

    private static string ChapterTitle(BibleBook book, int chapter)
    {
        return book.Name + (chapter == 0 ? " — wstęp" : " — rozdział " + chapter.ToString(CultureInfo.InvariantCulture));
    }

    private sealed class SpeechSettingsPanel : UserControl
    {
        private readonly SpeechController speech;
        private readonly SpeechSettings settings;
        private readonly ElevenLabsClient elevenLabs = new ElevenLabsClient();
        private readonly ComboBox engine = SelectionList("Silnik mowy");
        private readonly ComboBox systemVoice = SelectionList("Głos systemowy");
        private readonly TrackBar rate = new TrackBar {
            AccessibleName = "Prędkość mowy", Minimum = 50, Maximum = 200, Value = 100,
            TickFrequency = 10, SmallChange = 1, LargeChange = 10, Width = 260
        };
        private readonly Label rateValue = new Label { AutoSize = true };
        private readonly TrackBar volume = new TrackBar {
            AccessibleName = "Głośność", Minimum = 0, Maximum = 100, Value = 100,
            TickFrequency = 10, SmallChange = 1, LargeChange = 10, Width = 260
        };
        private readonly Label volumeValue = new Label { AutoSize = true };
        private readonly CheckBox readVerseNumbers = new CheckBox {
            Text = "Odczytuj numery wersetów", AutoSize = true
        };
        private readonly TextBox apiKey = new TextBox {
            AccessibleName = "Klucz API ElevenLabs", UseSystemPasswordChar = true, Width = 330
        };
        private readonly Button saveApiKey = new Button {
            Text = "Zapisz i sprawdź klucz API", AutoSize = true
        };
        private readonly Button removeApiKey = new Button {
            Text = "Usuń klucz API", AutoSize = true
        };
        private readonly ComboBox elevenVoice = SelectionList("Głos ElevenLabs");
        private readonly Button sample = new Button {
            Text = "Posłuchaj próbki", AutoSize = true
        };
        private readonly Label status = new Label {
            AutoSize = true, Margin = new Padding(3, 8, 3, 8)
        };
        private readonly Control systemVoiceField;
        private readonly Control rateField;
        private readonly Control volumeField;
        private readonly Control elevenVoiceField;
        private readonly FlowLayoutPanel elevenControls;
        private readonly List<SpeechVoice> coreVoices = new List<SpeechVoice>();
        private readonly List<SpeechVoice> sapi4Voices = new List<SpeechVoice>();
        private readonly List<SpeechVoice> sapi5Voices = new List<SpeechVoice>();
        private List<ElevenLabsVoice> voices = new List<ElevenLabsVoice>();
        private CancellationTokenSource voiceCancellation;
        private bool filling;
        private bool opened;

        internal SpeechSettingsPanel(SpeechController speech, SpeechSettings settings)
        {
            this.speech = speech;
            this.settings = settings;
            Dock = DockStyle.Fill;

            var content = new FlowLayoutPanel {
                Dock = DockStyle.Fill, AutoScroll = true, FlowDirection = FlowDirection.TopDown,
                WrapContents = false, Padding = new Padding(16), TabIndex = 0
            };
            AddField(content, "&Silnik mowy", engine, 260);
            systemVoiceField = AddField(content, "&Głos systemowy", systemVoice, 260);
            rateField = AddField(content, "&Prędkość mowy", rate, 260);
            rateValue.Margin = new Padding(0, 0, 0, 8);
            content.Controls.Add(rateValue);
            volumeField = AddField(content, "&Głośność", volume, 260);
            volumeValue.Margin = new Padding(0, 0, 0, 8);
            content.Controls.Add(volumeValue);
            readVerseNumbers.Margin = new Padding(0, 4, 0, 12);
            content.Controls.Add(readVerseNumbers);

            elevenControls = new FlowLayoutPanel {
                AutoSize = true, FlowDirection = FlowDirection.TopDown, WrapContents = false,
                Margin = Padding.Empty, TabStop = false
            };
            AddField(elevenControls, "&Klucz API ElevenLabs", apiKey, 330);
            var keyButtons = new FlowLayoutPanel {
                AutoSize = true, FlowDirection = FlowDirection.LeftToRight, WrapContents = false,
                Margin = new Padding(0, 0, 0, 8), TabStop = false
            };
            keyButtons.Controls.Add(saveApiKey);
            keyButtons.Controls.Add(removeApiKey);
            elevenControls.Controls.Add(keyButtons);
            elevenVoiceField = AddField(elevenControls, "Głos &ElevenLabs", elevenVoice, 260);
            content.Controls.Add(elevenControls);
            sample.Margin = new Padding(0, 4, 0, 8);
            content.Controls.Add(sample);
            content.Controls.Add(status);
            Controls.Add(content);

            LoadSpeechEngines();
            rate.Value = settings.RatePercent;
            UpdateRateDescription();
            volume.Value = settings.VolumePercent;
            UpdateVolumeDescription();
            readVerseNumbers.Checked = settings.ReadVerseNumbers;

            engine.SelectedIndexChanged += EngineChanged;
            systemVoice.SelectedIndexChanged += SystemVoiceChanged;
            rate.ValueChanged += RateChanged;
            volume.ValueChanged += VolumeChanged;
            readVerseNumbers.CheckedChanged += ReadVerseNumbersChanged;
            elevenVoice.SelectedIndexChanged += ElevenVoiceChanged;
            saveApiKey.Click += delegate { CheckAndSaveApiKey(); };
            removeApiKey.Click += delegate { RemoveApiKey(); };
            sample.Click += ToggleSample;
            speech.StateChanged += SpeechStateChanged;
            UpdateVisibility();
            UpdateSampleButton();
            UpdateApiKeyState();
        }

        internal void Open()
        {
            opened = true;
            if (settings.Engine == "elevenlabs" && settings.GetApiKey() != null && voices.Count == 0)
                LoadVoices(settings.GetApiKey(), false, false);
        }

        private void LoadSpeechEngines()
        {
            filling = true;
            try
            {
                try
                {
                    foreach (Windows.Media.SpeechSynthesis.VoiceInformation voice in
                        Windows.Media.SpeechSynthesis.SpeechSynthesizer.AllVoices)
                        coreVoices.Add(new SpeechVoice(voice.Id, voice.DisplayName));
                }
                catch (Exception)
                {
                    coreVoices.Clear();
                }

                sapi4Voices.AddRange(Sapi4.GetVoices());

                try
                {
                    using (var reader = new SpeechSynthesizer())
                    {
                        foreach (InstalledVoice installed in reader.GetInstalledVoices())
                        {
                            if (installed.Enabled)
                                sapi5Voices.Add(new SpeechVoice(
                                    installed.VoiceInfo.Name, installed.VoiceInfo.Name));
                        }
                    }
                }
                catch (Exception)
                {
                    sapi5Voices.Clear();
                }

                if (coreVoices.Count > 0)
                    engine.Items.Add(new SpeechEngine("core", "Core Voice"));
                if (sapi4Voices.Count > 0)
                    engine.Items.Add(new SpeechEngine("sapi4", "SAPI 4"));
                if (sapi5Voices.Count > 0)
                    engine.Items.Add(new SpeechEngine("sapi5", "SAPI 5"));
                engine.Items.Add(new SpeechEngine("elevenlabs", "ElevenLabs"));

                int selected = -1;
                for (int index = 0; index < engine.Items.Count; index++)
                {
                    if (((SpeechEngine)engine.Items[index]).Id == settings.Engine)
                    {
                        selected = index;
                        break;
                    }
                }
                engine.SelectedIndex = selected >= 0 ? selected : 0;
                settings.Engine = SelectedEngine;
                FillSystemVoices();
            }
            catch (Exception)
            {
                status.Text = "Nie udało się odczytać głosów systemu Windows.";
            }
            finally
            {
                filling = false;
            }
        }

        private string SelectedEngine
        {
            get
            {
                var selected = engine.SelectedItem as SpeechEngine;
                return selected == null ? "elevenlabs" : selected.Id;
            }
        }

        private void FillSystemVoices()
        {
            bool previous = filling;
            filling = true;
            systemVoice.BeginUpdate();
            systemVoice.Items.Clear();
            List<SpeechVoice> available = SelectedEngine == "core" ? coreVoices :
                SelectedEngine == "sapi4" ? sapi4Voices : sapi5Voices;
            foreach (SpeechVoice voice in available)
                systemVoice.Items.Add(voice);

            int selected = -1;
            for (int index = 0; index < available.Count; index++)
            {
                SpeechVoice voice = available[index];
                if ((SelectedEngine == "core" && voice.Id == settings.CoreVoiceId) ||
                    (SelectedEngine == "sapi4" && settings.MatchesSapi4Voice(voice)) ||
                    (SelectedEngine == "sapi5" && voice.Name == settings.SystemVoice))
                {
                    selected = index;
                    break;
                }
            }
            bool savedSapi4 = SelectedEngine == "sapi4" &&
                (!string.IsNullOrEmpty(settings.Sapi4VoiceId) || !string.IsNullOrEmpty(settings.Sapi4VoiceName));
            systemVoice.SelectedIndex = selected >= 0 ? selected :
                (available.Count == 0 || savedSapi4 ? -1 : 0);
            systemVoice.EndUpdate();
            filling = previous;
            if (systemVoice.SelectedItem != null &&
                (selected < 0 || (SelectedEngine == "sapi4" && string.IsNullOrEmpty(settings.Sapi4VoiceId))))
                SaveSelectedSystemVoice((SpeechVoice)systemVoice.SelectedItem);
        }

        private void SaveSelectedSystemVoice(SpeechVoice voice)
        {
            if (SelectedEngine == "core")
                settings.SetCoreVoice(voice);
            else if (SelectedEngine == "sapi4")
                settings.SetSapi4Voice(voice);
            else if (SelectedEngine == "sapi5")
                settings.SystemVoice = voice.Name;
        }

        private void EngineChanged(object sender, EventArgs args)
        {
            if (filling)
                return;
            speech.Stop();
            try
            {
                settings.Engine = SelectedEngine;
                FillSystemVoices();
                UpdateVisibility();
                UpdateSampleButton();
                if (opened && settings.Engine == "elevenlabs" && settings.GetApiKey() != null &&
                    voices.Count == 0)
                    LoadVoices(settings.GetApiKey(), false, false);
            }
            catch (Exception error)
            {
                ShowSettingsError("Nie udało się zapisać ustawienia. " + error.Message);
            }
        }

        private void SystemVoiceChanged(object sender, EventArgs args)
        {
            if (filling || systemVoice.SelectedItem == null)
                return;
            speech.Stop();
            try { SaveSelectedSystemVoice((SpeechVoice)systemVoice.SelectedItem); }
            catch (Exception error) { ShowSettingsError("Nie udało się zapisać głosu. " + error.Message); }
            UpdateSampleButton();
        }

        private void RateChanged(object sender, EventArgs args)
        {
            UpdateRateDescription();
            if (filling)
                return;
            speech.Stop();
            try { settings.RatePercent = rate.Value; }
            catch (Exception error) { ShowSettingsError("Nie udało się zapisać prędkości. " + error.Message); }
        }

        private void UpdateRateDescription()
        {
            string value = rate.Value.ToString(CultureInfo.InvariantCulture) + "%";
            rateValue.Text = "Wybrana prędkość: " + value;
            rate.AccessibleDescription = value;
        }

        private void VolumeChanged(object sender, EventArgs args)
        {
            UpdateVolumeDescription();
            if (filling)
                return;
            speech.Stop();
            try { settings.VolumePercent = volume.Value; }
            catch (Exception error) { ShowSettingsError("Nie udało się zapisać głośności. " + error.Message); }
        }

        private void UpdateVolumeDescription()
        {
            string value = volume.Value.ToString(CultureInfo.InvariantCulture) + "%";
            volumeValue.Text = "Wybrana głośność: " + value;
            volume.AccessibleDescription = value;
        }

        private void ReadVerseNumbersChanged(object sender, EventArgs args)
        {
            try { settings.ReadVerseNumbers = readVerseNumbers.Checked; }
            catch (Exception error) { ShowSettingsError("Nie udało się zapisać ustawienia. " + error.Message); }
        }

        private void ElevenVoiceChanged(object sender, EventArgs args)
        {
            if (filling || elevenVoice.SelectedIndex < 0 || elevenVoice.SelectedIndex >= voices.Count)
                return;
            speech.Stop();
            try { settings.SetElevenVoice(voices[elevenVoice.SelectedIndex]); }
            catch (Exception error) { ShowSettingsError("Nie udało się zapisać głosu. " + error.Message); }
            UpdateSampleButton();
        }

        private void CheckAndSaveApiKey()
        {
            string value = apiKey.Text.Trim();
            if (value.Length == 0)
            {
                ShowSettingsError("Wpisz klucz API ElevenLabs.");
                apiKey.Focus();
                return;
            }
            LoadVoices(value, true, true);
        }

        private async void LoadVoices(string key, bool saveKey, bool showSuccess)
        {
            if (string.IsNullOrWhiteSpace(key))
                return;
            if (voiceCancellation != null)
            {
                voiceCancellation.Cancel();
                voiceCancellation.Dispose();
            }
            voiceCancellation = new CancellationTokenSource();
            CancellationTokenSource request = voiceCancellation;
            SetBusy(true);
            status.Text = "Pobieranie głosów ElevenLabs…";
            try
            {
                List<ElevenLabsVoice> loaded = await elevenLabs.GetVoices(key, request.Token);
                if (request.IsCancellationRequested || IsDisposed)
                    return;
                if (loaded.Count == 0)
                    throw new ElevenLabsException("ElevenLabs nie zwrócił żadnych dostępnych głosów.");
                if (saveKey)
                    settings.SetApiKey(key);
                ApplyVoices(loaded);
                apiKey.Clear();
                UpdateApiKeyState();
                status.Text = "Dostępnych głosów ElevenLabs: " +
                    loaded.Count.ToString(CultureInfo.InvariantCulture) + ".";
                if (showSuccess)
                    MessageBox.Show(this, "Klucz API zapisany. " + status.Text,
                        "Dostępna Biblia", MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
            catch (OperationCanceledException)
            {
            }
            catch (ElevenLabsException error)
            {
                if (!request.IsCancellationRequested)
                    ShowSettingsError(error.Message);
            }
            catch (Exception)
            {
                if (!request.IsCancellationRequested)
                    ShowSettingsError("Nie udało się połączyć z ElevenLabs. Sprawdź połączenie i spróbuj ponownie.");
            }
            finally
            {
                if (!IsDisposed && voiceCancellation == request)
                {
                    voiceCancellation.Dispose();
                    voiceCancellation = null;
                    SetBusy(false);
                }
            }
        }

        private void ApplyVoices(List<ElevenLabsVoice> loaded)
        {
            filling = true;
            voices = loaded;
            elevenVoice.BeginUpdate();
            elevenVoice.Items.Clear();
            foreach (ElevenLabsVoice voice in voices)
                elevenVoice.Items.Add(voice);
            int selected = voices.FindIndex(voice => voice.Id == settings.ElevenVoiceId);
            elevenVoice.SelectedIndex = selected >= 0 ? selected : 0;
            elevenVoice.EndUpdate();
            filling = false;
            settings.SetElevenVoice(voices[elevenVoice.SelectedIndex]);
            UpdateSampleButton();
        }

        private void RemoveApiKey()
        {
            speech.Stop();
            if (voiceCancellation != null)
            {
                voiceCancellation.Cancel();
                voiceCancellation.Dispose();
                voiceCancellation = null;
            }
            try { settings.ClearApiKey(); }
            catch (Exception error) { ShowSettingsError("Nie udało się usunąć klucza. " + error.Message); return; }
            filling = true;
            voices.Clear();
            elevenVoice.Items.Clear();
            filling = false;
            apiKey.Clear();
            status.Text = "Klucz API ElevenLabs został usunięty.";
            UpdateApiKeyState();
            UpdateSampleButton();
        }

        private void ToggleSample(object sender, EventArgs args)
        {
            if (speech.ActiveOwner == this && speech.State != SpeechPlaybackState.Idle)
                speech.Stop();
            else
                speech.Toggle(this, "To jest próbka wybranego głosu.");
        }

        private void SpeechStateChanged(object sender, EventArgs args)
        {
            UpdateSampleButton();
        }

        private void UpdateSampleButton()
        {
            bool active = speech.ActiveOwner == this && speech.State != SpeechPlaybackState.Idle;
            sample.Text = active ? "Zatrzymaj próbkę" : "Posłuchaj próbki";
            sample.Enabled = active || (settings.Engine != "elevenlabs" ? systemVoice.SelectedItem != null :
                settings.GetApiKey() != null && !string.IsNullOrWhiteSpace(settings.ElevenVoiceId) &&
                voiceCancellation == null);
        }

        private void UpdateVisibility()
        {
            bool eleven = settings.Engine == "elevenlabs";
            systemVoiceField.Visible = !eleven;
            rateField.Visible = !eleven;
            rateValue.Visible = !eleven;
            volumeField.Visible = !eleven;
            volumeValue.Visible = !eleven;
            elevenControls.Visible = eleven;
            elevenVoiceField.Visible = eleven && settings.GetApiKey() != null;
        }

        private void UpdateApiKeyState()
        {
            bool saved = settings.GetApiKey() != null;
            apiKey.AccessibleDescription = saved ?
                "Klucz jest zapisany. Wpisz nowy, aby go zmienić." : null;
            removeApiKey.Enabled = saved && voiceCancellation == null;
            elevenVoiceField.Visible = settings.Engine == "elevenlabs" && saved;
        }

        private void SetBusy(bool busy)
        {
            saveApiKey.Enabled = !busy;
            saveApiKey.Text = busy ? "Sprawdzanie klucza API…" : "Zapisz i sprawdź klucz API";
            removeApiKey.Enabled = !busy && settings.GetApiKey() != null;
            elevenVoice.Enabled = !busy && voices.Count > 0;
            UpdateSampleButton();
        }

        private void ShowSettingsError(string message)
        {
            status.Text = message;
            MessageBox.Show(this, message, "Dostępna Biblia",
                MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                speech.StateChanged -= SpeechStateChanged;
                if (voiceCancellation != null)
                {
                    voiceCancellation.Cancel();
                    voiceCancellation.Dispose();
                    voiceCancellation = null;
                }
            }
            base.Dispose(disposing);
        }
    }

    private sealed class QuotePanel : UserControl
    {
        private readonly ComboBox category = SelectionList("Kategoria cytatu");
        private readonly Button draw = new Button { Text = "&Losuj cytat", AutoSize = true };
        private readonly Button save = new Button { Text = "&Zapisz do TXT", AutoSize = true };
        private readonly Button back = new Button { Text = "&Powrót", AutoSize = true };
        private readonly Label status = new Label {
            AutoSize = true, Margin = new Padding(3, 8, 3, 8)
        };
        private readonly TextBox result = ReadingBox("Wylosowany cytat");
        private readonly Control categoryField;

        internal IButtonControl DrawButton { get { return draw; } }

        internal QuotePanel()
        {
            Dock = DockStyle.Fill;
            var bar = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, TabIndex = 0 };
            categoryField = AddField(bar, "&Kategoria", category, 220);
            AddToolbarButtons(bar, draw, save, back);
            var layout = ReadingLayout(bar, result, status);
            Controls.Add(layout);
            category.Items.AddRange(QuoteCategories);
            category.SelectedIndex = 0;
            draw.Click += delegate { DrawQuote(); };
            save.Click += delegate {
                SaveText(this, status, "Zapisz cytat do pliku tekstowego",
                    "Cytat biblijny - " + DateTime.Today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), result.Text);
            };
            back.Click += delegate {
                ShowCategories();
                category.Focus();
            };
            ShowCategories();
        }

        private void ShowCategories()
        {
            result.Clear();
            result.Visible = false;
            categoryField.Visible = true;
            draw.Text = "&Losuj cytat";
            save.Visible = true;
            save.Enabled = false;
            back.Visible = false;
            status.Text = "Wybierz kategorię i naciśnij Losuj cytat.";
        }

        private async void DrawQuote()
        {
            category.Enabled = draw.Enabled = save.Enabled = back.Enabled = false;
            status.Text = "Losowanie cytatu…";
            try
            {
                string text = await ReadQuote((string)category.SelectedItem);
                if (IsDisposed)
                    return;
                result.Text = text;
                result.Visible = true;
                categoryField.Visible = false;
                draw.Text = "&Losuj ponownie";
                save.Visible = true;
                save.Enabled = true;
                back.Visible = true;
                status.Text = "Wylosowano cytat.";
                if (Visible)
                    FocusReading(result);
            }
            catch (Exception error)
            {
                if (!IsDisposed)
                {
                    string message = error is FormatException ? error.Message :
                        "Nie udało się pobrać cytatu. Sprawdź połączenie i spróbuj ponownie.";
                    if (Visible)
                        ShowMessage(this, status, message);
                    else
                        status.Text = message;
                }
            }
            finally
            {
                if (!IsDisposed)
                {
                    category.Enabled = draw.Enabled = back.Enabled = true;
                    save.Enabled = result.Visible && result.TextLength > 0;
                }
            }
        }
    }

    private sealed class SearchPanel : UserControl
    {
        private readonly TextBox query = new TextBox {
            AccessibleName = "Słowa kluczowe", AccessibleRole = AccessibleRole.Text,
            Width = 218, MaxLength = 250, TabIndex = 1
        };
        private readonly Button search = new Button { Text = "&Szukaj", AutoSize = true, TabIndex = 2 };
        private readonly Button previous = new Button { Text = "&Poprzednia strona", AutoSize = true, TabIndex = 3 };
        private readonly Button next = new Button { Text = "&Następna strona", AutoSize = true, TabIndex = 4 };
        private readonly Button save = new Button { Text = "&Zapisz do TXT", AutoSize = true, TabIndex = 5 };
        private readonly Label status = new Label {
            AutoSize = true, Margin = new Padding(3, 8, 3, 8),
            Text = "Wpisz słowo lub frazę i naciśnij Enter."
        };
        private readonly TextBox result = ReadingBox("Wyniki wyszukiwania w Biblii");
        private SearchPage displayed;
        private string displayedQuery;
        private int pageNumber;

        internal IButtonControl SearchButton { get { return search; } }

        internal SearchPanel()
        {
            Dock = DockStyle.Fill;
            var bar = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, TabIndex = 0 };
            AddField(bar, "Słowa &kluczowe", query, 218);
            AddToolbarButtons(bar, search, previous, next, save);
            var layout = ReadingLayout(bar, result, status);
            Controls.Add(layout);

            search.Click += delegate { LoadResults(query.Text.Trim(), null, 1); };
            previous.Click += delegate { LoadResults(displayedQuery, displayed.Previous, pageNumber - 1); };
            next.Click += delegate { LoadResults(displayedQuery, displayed.Next, pageNumber + 1); };
            save.Click += delegate {
                SaveText(this, status, "Zapisz wyniki wyszukiwania do pliku tekstowego",
                    "Wyniki wyszukiwania - strona " + pageNumber.ToString(CultureInfo.InvariantCulture), result.Text);
            };
            UpdateButtons();
        }

        private void UpdateButtons()
        {
            search.Enabled = true;
            previous.Enabled = displayed != null && displayed.Previous != null;
            next.Enabled = displayed != null && displayed.Next != null;
            save.Enabled = displayed != null && displayed.Results.Count > 0;
        }

        private async void LoadResults(string phrase, Uri link, int number)
        {
            if (phrase.Length == 0)
            {
                ShowMessage(this, status, "Wpisz słowo lub frazę do wyszukania.");
                query.Focus();
                return;
            }

            search.Enabled = previous.Enabled = next.Enabled = save.Enabled = false;
            query.ReadOnly = true;
            status.Text = "Wyszukiwanie w Biblii…";
            try
            {
                SearchPage loaded = await SearchBible(phrase, link);
                if (IsDisposed)
                    return;
                displayed = loaded;
                displayedQuery = phrase;
                pageNumber = number;
                if (loaded.Results.Count == 0)
                {
                    result.Clear();
                    if (Visible)
                    {
                        ShowMessage(this, status, "Brak wyników dla: „" + phrase + "”.");
                        query.Focus();
                    }
                    else
                        status.Text = "Brak wyników dla: „" + phrase + "”.";
                    return;
                }
                string header = "Wyniki dla: „" + phrase + "” — strona " + number.ToString(CultureInfo.InvariantCulture);
                result.Text = header + "\r\n\r\n" + string.Join("\r\n\r\n", loaded.Results) +
                    "\r\n\r\nŹródło: TwojaBiblia.pl. Biblia Tysiąclecia, wydanie V.";
                status.Text = header;
                if (Visible)
                    FocusReading(result);
            }
            catch (Exception error)
            {
                if (!IsDisposed)
                {
                    string message = error is FormatException ? error.Message :
                        "Nie udało się pobrać wyników. Sprawdź połączenie i spróbuj ponownie.";
                    if (Visible)
                        ShowMessage(this, status, message);
                    else
                        status.Text = message;
                }
            }
            finally
            {
                if (!IsDisposed)
                {
                    query.ReadOnly = false;
                    UpdateButtons();
                }
            }
        }
    }

    private sealed class BiblePanel : UserControl
    {
        private const int WholeBook = -1;
        private readonly SpeechController speech;
        private readonly SpeechSettings speechSettings;
        private readonly ComboBox testament = SelectionList("Co chcesz czytać");
        private readonly ComboBox bookList = SelectionList("Wybierz księgę");
        private readonly ComboBox chapterList = SelectionList("Wybierz rozdział");
        private readonly Button read = new Button {
            Text = "&Czytaj", AccessibleName = "Czytaj", AccessibleRole = AccessibleRole.PushButton,
            AutoSize = true, TabIndex = 6
        };
        private readonly Button listen = new Button {
            Text = "&Posłuchaj", AccessibleName = "Posłuchaj", AccessibleRole = AccessibleRole.PushButton,
            AutoSize = true, TabIndex = 7
        };
        private readonly Button stop = new Button {
            Text = "&Zatrzymaj", AccessibleName = "Zatrzymaj", AccessibleRole = AccessibleRole.PushButton,
            AutoSize = true, TabIndex = 8, Visible = false
        };
        private readonly Button save = new Button {
            Text = "&Zapisz do TXT", AccessibleName = "Zapisz do TXT", AccessibleRole = AccessibleRole.PushButton,
            AutoSize = true, TabIndex = 9
        };
        private readonly Label status = new Label { AutoSize = true, Margin = new Padding(3, 8, 3, 8) };
        private readonly TextBox result = ReadingBox("Tekst Biblii");
        private readonly Dictionary<BibleBook, int[]> chapters = new Dictionary<BibleBook, int[]>();
        private BibleBook loadedBook;
        private int loadedChapter;
        private int chapterRequest;
        private bool loadingChapters;
        private bool focusChaptersWhenLoaded;
        private bool fillingBooks;

        internal IButtonControl ReadButton { get { return read; } }

        internal BiblePanel(SpeechController speech, SpeechSettings speechSettings)
        {
            this.speech = speech;
            this.speechSettings = speechSettings;
            Dock = DockStyle.Fill;
            var bar = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, TabIndex = 0 };
            AddField(bar, "Co chcesz czytać", testament, 104);
            AddField(bar, "&Księga", bookList, 210);
            AddField(bar, "&Rozdział", chapterList, 100);
            AddToolbarButtons(bar, read, listen, stop, speech.CreateSleepTimerButton(), save);
            var layout = ReadingLayout(bar, result, status);
            Controls.Add(layout);

            testament.Items.AddRange(new object[] { "Cała Biblia", "Stary Testament", "Nowy Testament" });
            testament.SelectedIndex = 0;
            FillBooks();
            testament.SelectedIndexChanged += delegate {
                if (!fillingBooks)
                {
                    FillBooks();
                    LoadChapters();
                }
            };
            bookList.SelectedIndexChanged += delegate {
                if (!fillingBooks)
                    LoadChapters();
            };
            read.Click += ReadOrSave;
            listen.Click += ReadOrSave;
            stop.Click += delegate { speech.StopIfOwner(this, true); };
            save.Click += ReadOrSave;
            speech.StateChanged += SpeechStateChanged;
            read.Enabled = listen.Enabled = save.Enabled = chapterList.Enabled = false;
            UpdateSpeechButtons();
        }

        internal void Open()
        {
            if (chapterList.Items.Count == 0)
                LoadChapters();
        }

        internal Button Restore(ReadingBookmark item)
        {
            var book = BibleBooks.First(b => b.Code == item.BookCode);
            chapters[book] = item.Chapters;
            FillBooks(book);
            LoadChapters();
            chapterList.SelectedIndex = item.Chapter == WholeBook ? 0 : Array.IndexOf(item.Chapters, item.Chapter) + 1;
            loadedBook = book;
            loadedChapter = item.Chapter;
            result.Text = item.Text;
            status.Text = item.Title;
            speech.Toggle(this, item.SpeechText(), item);
            return listen;
        }

        private void FillBooks(BibleBook selected = null)
        {
            fillingBooks = true;
            if (selected != null)
                testament.SelectedIndex = 0;
            bookList.BeginUpdate();
            bookList.Items.Clear();
            foreach (BibleBook book in BibleBooks)
            {
                if (testament.SelectedIndex == 0 || book.NewTestament == (testament.SelectedIndex == 2))
                    bookList.Items.Add(book);
            }
            bookList.SelectedIndex = selected == null ? 0 : bookList.Items.IndexOf(selected);
            bookList.EndUpdate();
            fillingBooks = false;
        }

        protected override bool ProcessCmdKey(ref Message message, Keys keyData)
        {
            if (keyData == Keys.Enter && bookList.Focused && !bookList.DroppedDown)
            {
                if (chapterList.Enabled)
                    chapterList.Focus();
                else if (loadingChapters)
                    focusChaptersWhenLoaded = true;
                else
                    LoadChapters(focusChapter: true);
                return true;
            }
            return base.ProcessCmdKey(ref message, keyData);
        }

        private async void LoadChapters(bool focusChapter = false)
        {
            loadingChapters = true;
            focusChaptersWhenLoaded = focusChapter;
            int request = ++chapterRequest;
            var book = (BibleBook)bookList.SelectedItem;
            chapterList.Items.Clear();
            result.Clear();
            loadedBook = null;
            speech.StopIfOwner(this);
            read.Enabled = listen.Enabled = save.Enabled = chapterList.Enabled = false;
            status.Text = "Pobieranie listy rozdziałów…";
            try
            {
                int[] numbers;
                if (!chapters.TryGetValue(book, out numbers))
                {
                    numbers = await ReadChapterNumbers(book);
                    chapters[book] = numbers;
                }
                if (IsDisposed || request != chapterRequest)
                    return;
                chapterList.Items.Add("Całość");
                foreach (int number in numbers)
                    chapterList.Items.Add(number == 0 ? (object)"0 — Wstęp" : number);
                chapterList.SelectedIndex = 0;
                read.Enabled = listen.Enabled = save.Enabled = chapterList.Enabled = true;
                status.Text = "Wybierz księgę i rozdział.";
                loadingChapters = false;
                if (focusChaptersWhenLoaded && bookList.Focused)
                    chapterList.Focus();
                focusChaptersWhenLoaded = false;
            }
            catch (Exception error)
            {
                if (!IsDisposed && request == chapterRequest)
                {
                    loadingChapters = false;
                    focusChaptersWhenLoaded = false;
                    status.Text = error is FormatException ? error.Message :
                        "Nie udało się pobrać listy rozdziałów. Sprawdź połączenie.";
                    if (Visible)
                        ShowMessage(this, status, status.Text + " Wybierz księgę ponownie lub otwórz zakładkę jeszcze raz.");
                }
            }
        }

        private async Task<string> ReadWholeBook(BibleBook book)
        {
            var text = new StringBuilder();
            foreach (int number in chapters[book])
            {
                if (IsDisposed)
                    break;
                status.Text = "Pobieranie całej księgi… " + ChapterTitle(book, number);
                string chapterText = await ReadChapter(book, number);
                if (text.Length > 0)
                    text.AppendLine().AppendLine();
                text.Append(chapterText);
            }
            return text.ToString();
        }

        private async void ReadOrSave(object sender, EventArgs args)
        {
            if (!read.Enabled || chapterList.SelectedIndex < 0)
                return;
            var book = (BibleBook)bookList.SelectedItem;
            int chapter = chapterList.SelectedIndex == 0 ? WholeBook :
                chapters[book][chapterList.SelectedIndex - 1];
            bool saveRequested = sender == save;
            bool listenRequested = sender == listen;
            int expirations = speech.SleepExpirations;
            testament.Enabled = bookList.Enabled = chapterList.Enabled = read.Enabled =
                listen.Enabled = save.Enabled = false;
            try
            {
                if ((!saveRequested && !listenRequested) || loadedBook != book || loadedChapter != chapter)
                {
                    speech.StopIfOwner(this);
                    loadedBook = null;
                    result.Clear();
                    status.Text = chapter == WholeBook ? "Pobieranie całej księgi…" : "Pobieranie rozdziału…";
                    string text = chapter == WholeBook ? await ReadWholeBook(book) : await ReadChapter(book, chapter);
                    if (IsDisposed)
                        return;
                    result.Text = text;
                    loadedBook = book;
                    loadedChapter = chapter;
                }
                status.Text = chapter == WholeBook ? book + " — całość" : ChapterTitle(book, chapter);
                if (saveRequested && Visible)
                    SaveText(this, status, chapter == WholeBook ? "Zapisz całą księgę do pliku tekstowego" :
                        "Zapisz rozdział Biblii do pliku tekstowego", status.Text, result.Text);
                else if (listenRequested && Visible && expirations == speech.SleepExpirations)
                {
                    var item = new ReadingBookmark {
                        Text = result.Text, Title = status.Text, BookCode = book.Code, Chapter = chapter,
                        Chapters = chapters[book], SkipVerseNumbers = !speechSettings.ReadVerseNumbers
                    };
                    speech.Toggle(this, item.SpeechText(), item);
                }
                else if (Visible)
                    FocusReading(result);
            }
            catch (Exception error)
            {
                if (!IsDisposed)
                    ShowMessage(this, status, error is FormatException ? error.Message :
                        (chapter == WholeBook ? "Nie udało się pobrać całej księgi." : "Nie udało się pobrać rozdziału.") +
                        " Sprawdź połączenie i spróbuj ponownie.");
            }
            finally
            {
                if (!IsDisposed)
                {
                    testament.Enabled = bookList.Enabled = chapterList.Enabled = read.Enabled =
                        listen.Enabled = save.Enabled = true;
                    if (saveRequested && Visible)
                        save.Focus();
                }
            }
        }

        private void SpeechStateChanged(object sender, EventArgs args)
        {
            UpdateSpeechButtons();
        }

        private void UpdateSpeechButtons()
        {
            bool active = speech.ActiveOwner == this && speech.State != SpeechPlaybackState.Idle;
            stop.Visible = active;
            listen.Text = !active ? "&Posłuchaj" :
                speech.State == SpeechPlaybackState.Paused ? "&Wznów" : "&Pauza";
            listen.AccessibleName = listen.Text.Replace("&", "");
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
                speech.StateChanged -= SpeechStateChanged;
            base.Dispose(disposing);
        }
    }

    private sealed class ReaderWindow : Form
    {
        private readonly Button restore = new Button {
            Text = "Wznów ostatnie czytanie", AutoSize = true, Visible = false
        };
        private readonly SpeechSettings speechSettings;
        private readonly SpeechController speech;
        private readonly ComboBox day = SelectionList("Wybierz dzień");
        private readonly ComboBox month = SelectionList("Wybierz miesiąc");
        private readonly ComboBox year = SelectionList("Wybierz rok");
        private readonly ComboBox part = SelectionList("Część liturgii");
        private readonly Button read = new Button {
            Text = "&Czytaj", AccessibleName = "Czytaj", AccessibleRole = AccessibleRole.PushButton,
            AutoSize = true, TabIndex = 8
        };
        private readonly Button listen = new Button {
            Text = "&Posłuchaj", AccessibleName = "Posłuchaj", AccessibleRole = AccessibleRole.PushButton,
            AutoSize = true, TabIndex = 9
        };
        private readonly Button stop = new Button {
            Text = "&Zatrzymaj", AccessibleName = "Zatrzymaj", AccessibleRole = AccessibleRole.PushButton,
            AutoSize = true, TabIndex = 10, Visible = false
        };
        private readonly Button save = new Button {
            Text = "&Zapisz do TXT", AccessibleName = "Zapisz do TXT", AccessibleRole = AccessibleRole.PushButton,
            AutoSize = true, TabIndex = 11
        };
        private readonly TextBox result = ReadingBox("Treść liturgii");
        private readonly Label status = new Label { AutoSize = true, Text = "Wybierz datę i naciśnij Czytaj." };
        private DateTime? loadedDate;
        private Part loadedPart;

        internal ReaderWindow()
        {
            speechSettings = new SpeechSettings();
            speech = new SpeechController(this, speechSettings);
            Text = "Dostępna Biblia";
            ClientSize = new Size(740, 520);
            MinimumSize = new Size(610, 385);
            StartPosition = FormStartPosition.CenterScreen;
            Font = new Font("Segoe UI", 10);
            BackColor = Color.White;
            AutoScaleMode = AutoScaleMode.Font;

            var dateBar = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, TabIndex = 0 };
            AddToolbarButtons(dateBar, restore);
            AddField(dateBar, "&Dzień", day, 60);
            AddField(dateBar, "&Miesiąc", month, 115);
            AddField(dateBar, "&Rok", year, 78);
            AddField(dateBar, "C&zęść liturgii", part, 118);
            AddToolbarButtons(dateBar, read, listen, stop, speech.CreateSleepTimerButton(), save);
            var layout = ReadingLayout(dateBar, result, status);
            var tabs = new TabControl { Dock = DockStyle.Fill, AccessibleName = "Liturgia i Biblia" };
            var liturgyTab = new TabPage("Liturgia dnia");
            var bibleTab = new TabPage("Czytaj Biblię");
            var quoteTab = new TabPage("Losuj cytat");
            var searchTab = new TabPage("Wyszukaj");
            var settingsTab = new TabPage("Ustawienia");
            var bible = new BiblePanel(speech, speechSettings);
            var quotes = new QuotePanel();
            var searchPanel = new SearchPanel();
            var speechOptions = new SpeechSettingsPanel(speech, speechSettings);
            liturgyTab.Controls.Add(layout);
            bibleTab.Controls.Add(bible);
            quoteTab.Controls.Add(quotes);
            searchTab.Controls.Add(searchPanel);
            settingsTab.Controls.Add(speechOptions);
            tabs.TabPages.Add(liturgyTab);
            tabs.TabPages.Add(bibleTab);
            tabs.TabPages.Add(quoteTab);
            tabs.TabPages.Add(searchTab);
            tabs.TabPages.Add(settingsTab);
            tabs.SelectedIndexChanged += delegate {
                AcceptButton = tabs.SelectedTab == searchTab ? searchPanel.SearchButton :
                    tabs.SelectedTab == quoteTab ? quotes.DrawButton :
                    tabs.SelectedTab == bibleTab ? bible.ReadButton :
                    tabs.SelectedTab == liturgyTab ? read : null;
                if (tabs.SelectedTab == bibleTab)
                    bible.Open();
                if (tabs.SelectedTab == settingsTab)
                    speechOptions.Open();
            };
            Controls.Add(tabs);

            DateTime today = DateTime.Today;
            for (int index = 1; index <= 12; index++)
                month.Items.Add(Polish.DateTimeFormat.GetMonthName(index));
            for (int value = today.Year + 1; value >= 2000; value--)
                year.Items.Add(value);
            year.SelectedItem = today.Year;
            month.SelectedIndex = today.Month - 1;
            UpdateDays(today.Day);
            part.Items.AddRange(new object[] {
                "Cała liturgia", "Pierwsze czytanie", "Drugie czytanie", "Psalm", "Aklamacja", "Ewangelia"
            });
            part.SelectedIndex = (int)Part.All;
            month.SelectedIndexChanged += delegate { UpdateDays((int)day.SelectedItem); };
            year.SelectedIndexChanged += delegate { UpdateDays((int)day.SelectedItem); };
            read.Click += LoadReading;
            listen.Click += LoadReading;
            stop.Click += delegate { speech.StopIfOwner(this, true); };
            restore.Click += delegate {
                ReadingBookmark item = speech.SavedReading;
                if (item == null || speech.ActiveOwner != null)
                    return;
                if (!speech.CanRestore(item))
                {
                    ShowError("Wybierz w ustawieniach poprzedni silnik i głos, aby wznowić to czytanie.");
                    return;
                }
                if (item.BookCode != null)
                {
                    Button playback = bible.Restore(item);
                    tabs.SelectedTab = bibleTab;
                    playback.Focus();
                    return;
                }
                var date = new DateTime(item.DateTicks);
                year.SelectedItem = date.Year;
                month.SelectedIndex = date.Month - 1;
                day.SelectedItem = date.Day;
                part.SelectedIndex = item.PartIndex;
                loadedDate = date;
                loadedPart = (Part)item.PartIndex;
                result.Text = item.Text;
                status.Text = item.Title;
                speech.Toggle(this, item.SpeechText(), item);
                listen.Focus();
            };
            save.Click += LoadReading;
            speech.StateChanged += SpeechStateChanged;
            AcceptButton = read;
            Shown += delegate { tabs.Focus(); };
            FormClosed += delegate { speech.Dispose(); };
            UpdateSpeechButtons();
        }

        private void UpdateDays(int preferred)
        {
            int count = DateTime.DaysInMonth((int)year.SelectedItem, month.SelectedIndex + 1);
            day.BeginUpdate();
            day.Items.Clear();
            for (int value = 1; value <= count; value++)
                day.Items.Add(value);
            day.SelectedItem = Math.Min(preferred, count);
            day.EndUpdate();
        }

        private async void LoadReading(object sender, EventArgs args)
        {
            if (!read.Enabled)
                return;
            var date = new DateTime((int)year.SelectedItem, month.SelectedIndex + 1, (int)day.SelectedItem);
            var selectedPart = (Part)part.SelectedIndex;
            bool saveRequested = sender == save;
            bool listenRequested = sender == listen;
            int expirations = speech.SleepExpirations;
            restore.Enabled = read.Enabled = listen.Enabled = save.Enabled = day.Enabled = month.Enabled =
                year.Enabled = part.Enabled = false;
            try
            {
                if ((!saveRequested && !listenRequested) || loadedDate != date || loadedPart != selectedPart)
                {
                    speech.StopIfOwner(this);
                    loadedDate = null;
                    result.Clear();
                    status.Text = "Pobieranie czytań…";
                    string text = await ReadDay(date, selectedPart);
                    if (IsDisposed)
                        return;
                    if (text == null)
                    {
                        ShowError(Missing);
                        return;
                    }
                    result.Text = text;
                    loadedDate = date;
                    loadedPart = selectedPart;
                }
                status.Text = "Czytania z " + date.ToString("d MMMM yyyy", Polish);
                if (saveRequested)
                {
                    SaveText(this, status, "Zapisz liturgię do pliku tekstowego",
                        date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) + " - " + part.SelectedItem, result.Text);
                    return;
                }
                if (listenRequested)
                {
                    if (expirations == speech.SleepExpirations)
                        speech.Toggle(this, result.Text, new ReadingBookmark {
                            Text = result.Text, Title = status.Text + " — " + part.SelectedItem,
                            DateTicks = date.Ticks, PartIndex = (int)selectedPart
                        });
                    return;
                }
                FocusReading(result);
            }
            catch (Exception error)
            {
                string message = error is FormatException ? error.Message :
                    "Nie udało się pobrać czytań z TwojaBiblia.pl. Sprawdź połączenie i spróbuj ponownie.";
                if (!IsDisposed)
                    ShowError(message);
            }
            finally
            {
                if (!IsDisposed)
                {
                    restore.Enabled = read.Enabled = listen.Enabled = save.Enabled = day.Enabled = month.Enabled =
                        year.Enabled = part.Enabled = true;
                    if (saveRequested)
                        save.Focus();
                }
            }
        }

        private void SpeechStateChanged(object sender, EventArgs args)
        {
            UpdateSpeechButtons();
        }

        private void UpdateSpeechButtons()
        {
            restore.Visible = speech.SavedReading != null && speech.ActiveOwner == null;
            if (speech.SavedReading != null)
                restore.AccessibleName = restore.Text + ", " + speech.SavedReading.Title;
            bool active = speech.ActiveOwner == this && speech.State != SpeechPlaybackState.Idle;
            stop.Visible = active;
            listen.Text = !active ? "&Posłuchaj" :
                speech.State == SpeechPlaybackState.Paused ? "&Wznów" : "&Pauza";
            listen.AccessibleName = listen.Text.Replace("&", "");
        }

        private void ShowError(string message)
        {
            ShowMessage(this, status, message);
        }
    }
}
