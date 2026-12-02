using System;
using System.Runtime.InteropServices;

public static class BingFensterStil
{
    private const int UseImmersiveDarkMode = 20;
    private const int CaptionColor = 35;
    private const int TextColor = 36;

    private static readonly Guid AppModelProperties = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    private struct PropertyKey
    {
        public Guid Format;
        public int Id;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct PropertyValue
    {
        public ushort Type;
        private ushort reserved1, reserved2, reserved3;
        public IntPtr Text;
        private IntPtr unionPadding;
    }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IPropertyStore
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetAt(int index, out PropertyKey key);
        [PreserveSig] int GetValue(ref PropertyKey key, out PropertyValue value);
        [PreserveSig] int SetValue(ref PropertyKey key, ref PropertyValue value);
    }

    [DllImport("shell32.dll", ExactSpelling = true)]
    private static extern int SHGetPropertyStoreForWindow(
        IntPtr window, ref Guid interfaceId, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore store);

    [DllImport("dwmapi.dll", ExactSpelling = true)]
    private static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);

    public static void SetTitleBar(IntPtr window, bool dark, int background, int foreground)
    {
        int mode = dark ? 1 : 0;
        DwmSetWindowAttribute(window, UseImmersiveDarkMode, ref mode, sizeof(int));
        // Windows 11 can match the caption to the selected application palette.
        // Older versions keep their system caption colors if these attributes are unsupported.
        DwmSetWindowAttribute(window, CaptionColor, ref background, sizeof(int));
        DwmSetWindowAttribute(window, TextColor, ref foreground, sizeof(int));
    }

    public static void SetTaskbarIdentity(IntPtr window, string launcher)
    {
        bool clear = String.IsNullOrEmpty(launcher);
        Guid interfaceId = typeof(IPropertyStore).GUID;
        IPropertyStore store;
        if (SHGetPropertyStoreForWindow(window, ref interfaceId, out store) < 0)
            return;

        try
        {
            SetAppProperty(store, 2, clear ? null : "\"" + launcher + "\"");
            SetAppProperty(store, 3, clear ? null : launcher + ",0");
            SetAppProperty(store, 4, clear ? null : "Bing-Archiv");
            // Setting the ID last tells Explorer to refresh the taskbar button.
            SetAppProperty(store, 5, clear ? null : "OGKrizNice.BingArchiv.WallpaperDownloader");
        }
        finally
        {
            Marshal.ReleaseComObject(store);
        }
    }

    private static void SetAppProperty(IPropertyStore store, int id, string text)
    {
        var key = new PropertyKey { Format = AppModelProperties, Id = id };
        var value = new PropertyValue();
        if (text != null)
        {
            value.Type = 31; // VT_LPWSTR. An empty value removes the property.
            value.Text = Marshal.StringToCoTaskMemUni(text);
        }
        try
        {
            store.SetValue(ref key, ref value);
        }
        finally
        {
            Marshal.FreeCoTaskMem(value.Text);
        }
    }
}
