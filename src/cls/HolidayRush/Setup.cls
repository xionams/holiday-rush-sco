/// One-command install entry point. Run() is idempotent: it is called at the end of the image
/// build (iris.script) and again by the tests, and a second call changes nothing.
/// Later tasks add one call each to Run().
Class HolidayRush.Setup
{

/// Where the Dockerfile puts the CrunchCo CSVs.
Parameter DATASETDIR = "/opt/holidayrush/dataset";

/// verbose=1 prints what the dataset load did (the image build uses it; tests stay quiet).
ClassMethod Run(verbose As %Boolean = 0) As %Status
{
    quit ##class(HolidayRush.Dataset).Load(..#DATASETDIR, verbose)
}

}
