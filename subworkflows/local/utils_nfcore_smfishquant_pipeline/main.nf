//
// Subworkflow with functionality specific to the adamrtalbot/smfishquant pipeline
//

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT FUNCTIONS / MODULES / SUBWORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { UTILS_NFSCHEMA_PLUGIN     } from '../../nf-core/utils_nfschema_plugin'
include { paramsSummaryMap          } from 'plugin/nf-schema'
include { samplesheetToList         } from 'plugin/nf-schema'
include { paramsHelp                } from 'plugin/nf-schema'
include { completionEmail           } from '../../nf-core/utils_nfcore_pipeline'
include { completionSummary         } from '../../nf-core/utils_nfcore_pipeline'
include { UTILS_NFCORE_PIPELINE     } from '../../nf-core/utils_nfcore_pipeline'
include { UTILS_NEXTFLOW_PIPELINE   } from '../../nf-core/utils_nextflow_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    SUBWORKFLOW TO INITIALISE PIPELINE
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow PIPELINE_INITIALISATION {

    take:
    version           // boolean: Display version and exit
    validate_params   // boolean: Boolean whether to validate parameters against the schema at runtime
    monochrome_logs   // boolean: Do not use coloured log outputs
    nextflow_cli_args //   array: List of positional nextflow CLI args
    outdir            //  string: The output directory where the results will be saved
    input             //  string: Path to input samplesheet
    help              // boolean: Display help message and exit
    help_full         // boolean: Show the full help message
    show_hidden       // boolean: Show hidden parameters in the help message

    main:

    ch_versions = channel.empty()

    //
    // Print version and exit if required and dump pipeline parameters to JSON file
    //
    UTILS_NEXTFLOW_PIPELINE (
        version,
        true,
        outdir,
        workflow.profile.tokenize(',').intersect(['conda', 'mamba']).size() >= 1
    )

    //
    // Validate parameters and generate parameter summary to stdout
    //

    def before_text = ""
    def after_text = ""
    before_text = """
-\033[2m----------------------------------------------------\033[0m-
                                        \033[0;32m,--.\033[0;30m/\033[0;32m,-.\033[0m
\033[0;34m        ___     __   __   __   ___     \033[0;32m/,-._.--~\'\033[0m
\033[0;34m  |\\ | |__  __ /  ` /  \\ |__) |__         \033[0;33m}  {\033[0m
\033[0;34m  | \\| |       \\__, \\__/ |  \\ |___     \033[0;32m\\`-._,-`-,\033[0m
                                        \033[0;32m`._,._,\'\033[0m
\033[0;35m  adamrtalbot/smfishquant ${workflow.manifest.version}\033[0m
-\033[2m----------------------------------------------------\033[0m-
"""
    after_text = """${workflow.manifest.doi ? "\n* The pipeline\n" : ""}${workflow.manifest.doi.tokenize(",").collect { doi -> "    https://doi.org/${doi.trim().replace('https://doi.org/','')}"}.join("\n")}${workflow.manifest.doi ? "\n" : ""}
* The nf-core framework
    https://doi.org/10.1038/s41587-020-0439-x

* Software dependencies
    https://github.com/adamrtalbot/smfishquant/blob/master/CITATIONS.md
"""
    if (monochrome_logs) {
        before_text = before_text.replaceAll(/\033\[[0-9;]*m/, '')
    }

    command = "nextflow run ${workflow.manifest.name} -profile <docker/singularity/.../institute> --input samplesheet.csv --outdir <OUTDIR>"

    UTILS_NFSCHEMA_PLUGIN (
        workflow,
        validate_params,
        null,
        help,
        help_full,
        show_hidden,
        before_text,
        after_text,
        command,
        null
    )

    //
    // Check config provided to the pipeline
    //
    UTILS_NFCORE_PIPELINE (
        nextflow_cli_args
    )

    //
    // Custom validation for pipeline parameters
    //
    validateInputParameters()

    //
    // Create channel from input file provided through params.input
    //

    // One row per image, with exactly one of zarr and raw (assets/schema_input.json), and meta.analysis ('spots'
    // when the column is absent or empty). nf-schema reads numeric image IDs as integers, so meta.id is made a string,
    // and gives an empty optional column as [], which is made null (an empty cell in samples.csv, not '[]').
    // Locations are strings and are never staged here: URLs and absolute paths are kept as given, a relative path
    // is resolved against the samplesheet's directory.
    def ch_rows = channel.fromList(samplesheetToList(input, "${projectDir}/assets/schema_input.json"))
        .map { meta, zarr, raw ->
            [ meta.collectEntries { k, v -> [ k, v == [] ? null : v ] } + [ id: meta.id.toString() ], zarr, raw ]
        }
        .branch { _meta, zarr_value, _raw_value ->
            zarr: zarr_value
            raw: true
        }

    // zarr rows: [ meta, zarr ], analysed directly
    def ch_zarr = ch_rows.zarr
        .map { meta, zarr, _raw ->
            def location = resolveLocation(zarr, file(input).parent)
            [ meta, preflightZarr(meta.id, location, params.skip_zarr_check, params.zarr_anon, { String url -> file(url).exists() }) ]
        }

    // raw rows: [ meta, raw ], converted to OME-Zarr, then analysed
    def ch_raw = ch_rows.raw
        .map { meta, _zarr, raw -> [ meta, resolveLocation(raw, file(input).parent) ] }

    emit:
    zarr     = ch_zarr     // channel: [ val(meta), val(zarr) ]
    raw      = ch_raw      // channel: [ val(meta), val(raw) ]
    versions = ch_versions
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    SUBWORKFLOW FOR PIPELINE COMPLETION
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow PIPELINE_COMPLETION {

    take:
    email           //  string: email address
    email_on_fail   //  string: email address sent on pipeline failure
    plaintext_email // boolean: Send plain-text email instead of HTML
    outdir          //    path: Path to output directory where results will be published
    monochrome_logs // boolean: Disable ANSI colour codes in log output
    multiqc_report  //  string: Path to MultiQC report

    main:
    summary_params = paramsSummaryMap(workflow, parameters_schema: "nextflow_schema.json")
    def multiqc_reports = multiqc_report.toList()

    //
    // Completion email and summary
    //
    workflow.onComplete {
        if (email || email_on_fail) {
            completionEmail(
                summary_params,
                email,
                email_on_fail,
                plaintext_email,
                outdir,
                monochrome_logs,
                multiqc_reports.isBound() ? multiqc_reports.getVal() : [],
            )
        }

        completionSummary(monochrome_logs)

    }

    workflow.onError {
        log.error "Pipeline failed. Please refer to troubleshooting docs for common issues: https://nf-co.re/docs/running/troubleshooting"
    }
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// zarr or raw location: URLs and absolute paths are kept as given; a relative path is resolved against the samplesheet's directory
//
def resolveLocation(location, samplesheet_dir) {
    return location ==~ /^([a-z][a-z0-9+.-]*:\/\/|\/).*/ ? location : samplesheet_dir.resolve(location).normalize().toUriString()
}

//
// Anonymous HTTPS HEAD request, no credentials: returns the HTTP status code. Used for gs:// locations so the
// head node needs no nf-google plugin.
//
def httpHeadStatus(String url) {
    def conn = new URL(url).openConnection() as HttpURLConnection
    conn.setRequestMethod('HEAD')
    conn.setConnectTimeout(10000)
    conn.setReadTimeout(10000)
    return conn.getResponseCode()
}

//
// Preflight check, on the head node, that <zarr>/.zattrs (Zarr v2) or <zarr>/zarr.json (Zarr v3) exists.
// Returns [level, message] with level 'ok', 'warn' or 'error'; reportZarrCheck acts on it. exists is a
// closure (String -> boolean) and head a closure (String -> HTTP status), both injectable for tests.
// Known limit: the head node uses Nextflow's credential chain, the task reads with fsspec and its own
// credentials, so the two can disagree. Only a clean "does not exist" on s3:// or https:// (or 404 on
// gs://) is an error; local paths (the workers may not share the file system), --zarr_anon on s3:// and
// exceptions only warn. gs:// is probed with an anonymous HTTPS HEAD to storage.googleapis.com; 401, 403
// or a network error only warn because the bucket may be private.
//
def checkZarrLocation(image_id, zarr, Closure exists, anon = false, Closure head = { String url -> httpHeadStatus(url) }) {
    def base = zarr.toString().replaceAll('/+$', '')
    def markers = ['.zattrs', 'zarr.json']
    def notFound = "no .zattrs (Zarr v2) or zarr.json (Zarr v3)"
    if (base.startsWith('gs://')) {
        def https = 'https://storage.googleapis.com/' + base.substring(5)
        def statuses = []
        try {
            statuses = markers.collect { marker -> head.call("${https}/${marker}".toString()) }
        } catch (Exception e) {
            return [level: 'warn', message: "Cannot check OME-Zarr of image '${image_id}' at ${zarr} from the head node (anonymous HTTPS to storage.googleapis.com): ${e.message}. The task reads it with its own credentials."]
        }
        if (statuses.any { s -> s == 200 }) {
            return [level: 'ok', message: '']
        }
        if (statuses.every { s -> s == 404 }) {
            return [level: 'error', message: "OME-Zarr of image '${image_id}' not found at ${zarr}: ${notFound}. Check the 'zarr' column of the samplesheet, or use --skip_zarr_check to skip this check."]
        }
        return [level: 'warn', message: "Cannot check OME-Zarr of image '${image_id}' at ${zarr}: anonymous HTTPS got status ${statuses.join('/')}, the bucket may be private. The task reads it with its own credentials."]
    }
    def remote = zarr ==~ /^(s3:\/\/|https:\/\/).*/
    def found
    try {
        found = markers.any { m -> exists.call("${base}/${m}".toString()) }
    } catch (Exception e) {
        return [level: 'warn', message: "Cannot check OME-Zarr of image '${image_id}' at ${zarr} (${base}/.zattrs or zarr.json) from the head node: ${e.message}. The task may still be able to read it."]
    }
    if (found) {
        return [level: 'ok', message: '']
    }
    if (!remote) {
        return [level: 'warn', message: "OME-Zarr of image '${image_id}' not found at ${zarr} (${notFound}) on the head node. The path must be visible on the compute nodes (bind mount or PVC), or give a URL instead."]
    }
    if (anon && zarr.startsWith('s3://')) {
        return [level: 'warn', message: "OME-Zarr of image '${image_id}' not found at ${zarr} (${notFound}) with the head node's credentials; --zarr_anon is set, so the task may still read it."]
    }
    return [level: 'error', message: "OME-Zarr of image '${image_id}' not found at ${zarr}: ${notFound}. Check the 'zarr' column of the samplesheet, or use --skip_zarr_check to skip this check."]
}

//
// Run the check unless skipped; error or warn as the result says. Returns the location unchanged.
//
def preflightZarr(image_id, zarr, skip, anon, Closure exists, Closure head = { String url -> httpHeadStatus(url) }) {
    if (skip && zarr.toString().startsWith('gs://')) {
        log.info("gs:// location of image '${image_id}' not checked (--skip_zarr_check)")
    }
    if (!skip) {
        def result = checkZarrLocation(image_id, zarr, exists, anon, head)
        if (result.level == 'ok' && zarr.toString().startsWith('gs://')) {
            log.info("gs:// location of image '${image_id}' checked over anonymous HTTPS: found")
        }
        if (result.level == 'error') {
            error(result.message)
        }
        if (result.level == 'warn') {
            log.warn(result.message)
        }
    }
    return zarr
}

//
// Check and validate pipeline parameters
//
def validateInputParameters() {
    genomeExistsError()
}

//
// Get attribute from genome config file e.g. fasta
//
def getGenomeAttribute(attribute) {
    if (params.genomes && params.genome && params.genomes.containsKey(params.genome)) {
        if (params.genomes[ params.genome ].containsKey(attribute)) {
            return params.genomes[ params.genome ][ attribute ]
        }
    }
    return null
}

//
// Exit pipeline if incorrect --genome key provided
//
def genomeExistsError() {
    if (params.genomes && params.genome && !params.genomes.containsKey(params.genome)) {
        def error_string = "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~\n" +
            "  Genome '${params.genome}' not found in any config files provided to the pipeline.\n" +
            "  Currently, the available genome keys are:\n" +
            "  ${params.genomes.keySet().join(", ")}\n" +
            "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
        error(error_string)
    }
}
//
// Generate methods description for MultiQC
//
def toolCitationText() {
    // TODO nf-core: Optionally add in-text citation tools to this list.
    // Can use ternary operators to dynamically construct based conditions, e.g. params["run_xyz"] ? "Tool (Foo et al. 2023)" : "",
    // Uncomment function in methodsDescriptionText to render in MultiQC report
    def citation_text = [
            "Tools used in the workflow included:",
            "FastQC (Andrews 2010),",
            "MultiQC (Ewels et al. 2016)",
            "."
        ].join(' ').trim()

    return citation_text
}

def toolBibliographyText() {
    // TODO nf-core: Optionally add bibliographic entries to this list.
    // Can use ternary operators to dynamically construct based conditions, e.g. params["run_xyz"] ? "<li>Author (2023) Pub name, Journal, DOI</li>" : "",
    // Uncomment function in methodsDescriptionText to render in MultiQC report
    def reference_text = [
            "<li>Andrews S, (2010) FastQC, URL: https://www.bioinformatics.babraham.ac.uk/projects/fastqc/).</li>",
            "<li>Ewels, P., Magnusson, M., Lundin, S., & Käller, M. (2016). MultiQC: summarize analysis results for multiple tools and samples in a single report. Bioinformatics , 32(19), 3047–3048. doi: /10.1093/bioinformatics/btw354</li>"
        ].join(' ').trim()

    return reference_text
}

def methodsDescriptionText(mqc_methods_yaml) {
    // Convert  to a named map so can be used as with familiar NXF ${workflow} variable syntax in the MultiQC YML file
    def meta = [:]
    meta.workflow = workflow.toMap()
    meta["manifest_map"] = workflow.manifest.toMap()

    // Pipeline DOI
    if (meta.manifest_map.doi) {
        // Using a loop to handle multiple DOIs
        // Removing `https://doi.org/` to handle pipelines using DOIs vs DOI resolvers
        // Removing ` ` since the manifest.doi is a string and not a proper list
        def temp_doi_ref = ""
        def manifest_doi = meta.manifest_map.doi.tokenize(",")
        manifest_doi.each { doi_ref ->
            temp_doi_ref += "(doi: <a href=\'https://doi.org/${doi_ref.replace("https://doi.org/", "").replace(" ", "")}\'>${doi_ref.replace("https://doi.org/", "").replace(" ", "")}</a>), "
        }
        meta["doi_text"] = temp_doi_ref.substring(0, temp_doi_ref.length() - 2)
    } else meta["doi_text"] = ""
    meta["nodoi_text"] = meta.manifest_map.doi ? "" : "<li>If available, make sure to update the text to include the Zenodo DOI of version of the pipeline used. </li>"

    // Tool references
    meta["tool_citations"] = ""
    meta["tool_bibliography"] = ""

    // TODO nf-core: Only uncomment below if logic in toolCitationText/toolBibliographyText has been filled!
    // meta["tool_citations"] = toolCitationText().replaceAll(", \\.", ".").replaceAll("\\. \\.", ".").replaceAll(", \\.", ".")
    // meta["tool_bibliography"] = toolBibliographyText()


    def methods_text = mqc_methods_yaml.text

    def engine =  new groovy.text.SimpleTemplateEngine()
    def description_html = engine.createTemplate(methods_text).make(meta)

    return description_html.toString()
}
