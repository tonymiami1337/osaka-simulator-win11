using System;
using System.IO;
using System.Security.Cryptography;

public static class SettingsTextureCodec
{
    public const int Size = 512;
    private const int HeaderSize = 18;
    private const int FooterOffset = 137396;
    private const string ArchiveHash = "9314F5F4EA5544BA4915283C1E6653F392D79A9DE3F720352FE18A1EB82F61E4";
    private static readonly byte[] Key = { 0x54, 0x32, 0x89, 0x75 };

    public static byte[] ReadPixels(byte[] archive)
    {
        VerifyArchive(archive);
        var encoded = new byte[FooterOffset];
        for (int index = 0; index < encoded.Length; index++)
            encoded[index] = (byte)(archive[index] ^ Key[index & 3]);

        var pixels = new byte[Size * Size * 4];
        int source = HeaderSize;
        for (int row = Size - 1; row >= 0; row--)
        {
            int column = 0;
            while (column < Size)
            {
                int packet = encoded[source++];
                int count = (packet & 127) + 1;
                bool repeat = (packet & 128) != 0;
                int byteCount = (repeat ? 1 : count) * 4;
                if (count > Size - column || byteCount > encoded.Length - source)
                    throw new InvalidDataException("Invalid settings texture packet.");
                int destination = (row * Size + column) * 4;
                if (repeat)
                {
                    for (int step = 0; step < count; step++)
                        Buffer.BlockCopy(encoded, source, pixels, destination + step * 4, 4);
                }
                else
                {
                    Buffer.BlockCopy(encoded, source, pixels, destination, byteCount);
                }
                source += byteCount;
                column += count;
            }
        }
        return pixels;
    }

    public static byte[] ReplacePixels(byte[] archive, byte[] pixels)
    {
        VerifyArchive(archive);
        if (pixels.Length != Size * Size * 4)
            throw new ArgumentException("The settings texture must be 512 x 512.", "pixels");

        var encoded = new MemoryStream(FooterOffset);
        using (encoded)
        {
            for (int row = Size - 1; row >= 0; row--)
                EncodeRow(encoded, pixels, row * Size);
            if (encoded.Length > FooterOffset - HeaderSize)
                throw new InvalidDataException("The translated settings texture does not fit its archive entry.");

            byte[] result = (byte[])archive.Clone();
            byte[] payload = encoded.ToArray();
            for (int index = HeaderSize; index < FooterOffset; index++)
            {
                int payloadIndex = index - HeaderSize;
                byte value = payloadIndex < payload.Length ? payload[payloadIndex] : (byte)0;
                result[index] = (byte)(value ^ Key[index & 3]);
            }
            return result;
        }
    }

    private static void EncodeRow(Stream output, byte[] pixels, int row)
    {
        for (int column = 0; column < Size;)
        {
            int start = row + column;
            int max = Math.Min(start + 128, row + Size);
            int end = start + 1;
            while (end < max && SamePixel(pixels, start, end))
                end++;

            bool repeat = end > start + 1;
            if (!repeat)
            {
                while (end < max && (end + 1 == max || !SamePixel(pixels, end, end + 1)))
                    end++;
            }
            int count = end - start;
            output.WriteByte((byte)((repeat ? 128 : 0) | (count - 1)));
            output.Write(pixels, start * 4, (repeat ? 1 : count) * 4);
            column += count;
        }
    }

    private static bool SamePixel(byte[] pixels, int first, int second)
    {
        first *= 4;
        second *= 4;
        return pixels[first] == pixels[second] && pixels[first + 1] == pixels[second + 1]
            && pixels[first + 2] == pixels[second + 2] && pixels[first + 3] == pixels[second + 3];
    }

    private static void VerifyArchive(byte[] archive)
    {
        using (SHA256 sha = SHA256.Create())
        {
            string hash = BitConverter.ToString(sha.ComputeHash(archive)).Replace("-", "");
            if (hash != ArchiveHash)
                throw new InvalidDataException("Unsupported model/texture02.bin. Use the unmodified archive from the supported game build.");
        }
    }
}
