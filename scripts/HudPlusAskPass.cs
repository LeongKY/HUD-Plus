// SPDX-License-Identifier: MIT
using System;
using System.IO.Pipes;

internal static class HudPlusAskPass
{
    private static int Main(string[] args)
    {
        string pipeName = Environment.GetEnvironmentVariable("HUDPLUS_PASSWORD_PIPE");
        if (String.IsNullOrEmpty(pipeName) || args.Length != 1)
            return 1;

        string prompt = args[0].Trim();
        if (!prompt.Equals("Password:", StringComparison.OrdinalIgnoreCase) &&
            !(prompt.StartsWith("root@", StringComparison.Ordinal) &&
              prompt.EndsWith("'s password:", StringComparison.OrdinalIgnoreCase)))
            return 1;

        try
        {
            using (var pipe = new NamedPipeClientStream(".", pipeName, PipeDirection.In))
            {
                pipe.Connect(5000);
                using (var output = Console.OpenStandardOutput())
                    pipe.CopyTo(output);
            }
            return 0;
        }
        catch (System.IO.IOException) { return 1; }
        catch (TimeoutException) { return 1; }
    }
}
