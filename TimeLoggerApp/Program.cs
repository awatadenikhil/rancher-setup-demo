Console.WriteLine("Time Logger Application Started");
Console.WriteLine("Logging current time every 1 minute...");
Console.WriteLine("--------------------------------------");

while (true)
{
    Console.WriteLine($"Current Time: {DateTime.Now:yyyy-MM-dd HH:mm:ss}");

    await Task.Delay(TimeSpan.FromMinutes(1));
}