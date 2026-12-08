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
    https://github.com/adamrtalbot/smfishquant/blob/main/CITATIONS.md
"""
    if (monochrome_logs) {
        before_text = before_text.replaceAll(/\033\[[0-9;]*m/, '')
    }

    command = "nextflow run ${workflow.manifest.name} -profile <docker/singularity/...> --input samplesheet.csv --outdir <OUTDIR>"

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
    // meta.planes holds the row's effective plane lists (its own plane cells, else the plane parameters). They are
    // resolved here, before any task runs, so a row with a column of the other analysis or with clashing channel
    // names fails at once with an error that names the row.
    def ch_rows = channel.fromList(
        samplesheetToList(input, "${projectDir}/assets/schema_input.json").collect { row ->
            def cells = row.collect { v -> v == [] ? null : v }
            def meta = cells[0].collectEntries { k, v -> [ k, v == [] ? null : v ] } + [ id: cells[0].id.toString() ]
            def plane_cells = [ channel: cells[3], z: cells[4], t: cells[5], projection: cells[6], nuclei_channel: cells[7], nuclei_z: cells[8] ]
            [ meta + [ planes: resolvePlaneLists(meta.id, meta.analysis, plane_cells, params) ], cells[1], cells[2] ]
        }
    )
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

    // raw rows: [ meta, raw ], converted to OME-Zarr, then analysed. meta holds only samplesheet data here: the plane
    // lists come from the plane parameters, and as part of the conversion tasks' hash a new --z (for example) would
    // copy and convert every raw image again on -resume. raw_planes carries them to the converted rows by meta.id.
    def ch_raw = ch_rows.raw
        .map { meta, _zarr, raw -> [ meta.findAll { k, _v -> k != 'planes' }, resolveLocation(raw, file(input).parent) ] }
    def ch_raw_planes = ch_rows.raw
        .map { meta, _zarr, _raw -> [ meta.id, meta.planes ] }

    emit:
    zarr       = ch_zarr       // channel: [ val(meta), val(zarr) ], meta.planes the row's effective plane lists
    raw        = ch_raw        // channel: [ val(meta), val(raw) ], meta without planes
    raw_planes = ch_raw_planes // channel: [ val(id), val(planes) ], effective plane lists of the raw rows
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
// One list of plane values from a parameter (items separated by ',') or a samplesheet cell (items separated by ';').
// kind 'index': 0-based integers and 'a-b' ranges, e.g. '0-4,10' -> [0, 1, 2, 3, 4, 10]; 'label': channel labels;
// 'projection': 'none' or 'max'. Duplicates collapse to one, in first-seen order. where names the source in errors.
//
def parsePlaneList(value, String kind, String sep, String where) {
    def items = value instanceof Number ? [ value.toString() ] : value.toString().tokenize(sep)*.trim().findAll { item -> item }
    def values = items.collectMany { item ->
        if (kind == 'label') {
            return [ item ]
        }
        if (kind == 'projection') {
            if (!(item in [ 'none', 'max' ])) {
                error("${where}: projection '${item}' is not 'none' or 'max'")
            }
            return [ item ]
        }
        def range = item =~ /^(\d+)\s*-\s*(\d+)$/
        if (range.matches()) {
            def (first, last) = [ range.group(1).toInteger(), range.group(2).toInteger() ]
            if (first > last) {
                error("${where}: range '${item}' goes down; write it as '${last}-${first}'")
            }
            return (first..last).toList()
        }
        if (!(item ==~ /^\d+$/)) {
            error("${where}: '${item}' is not a 0-based index or an 'a-b' range")
        }
        return [ item.toInteger() ]
    }.unique()
    if (!values) {
        error("${where}: no values in '${value}'")
    }
    return values
}

//
// Channel label as used in plane names and file names: characters other than [A-Za-z0-9.-] become '_'
//
def planeLabel(String channel) {
    return channel.replaceAll(/[^A-Za-z0-9.-]/, '_')
}

//
// One effective plane list of a row: its cell (items separated by ';') if set, else the parameter (items separated by ',')
//
def rowPlaneList(String image_id, Map cells, String column, Map plane_params, String param, String kind) {
    return cells[column] != null
        ? parsePlaneList(cells[column], kind, ';', "Samplesheet row '${image_id}', column '${column}'")
        : parsePlaneList(plane_params[param], kind, ',', "--${param}")
}

//
// Effective plane lists of one samplesheet row: [ channel: [...], z: [...], t: [...], projection: [...] ].
// Spot rows take the cells channel, z, t and projection, else --channel, --z, --t and --projection.
// Nuclei rows take nuclei_channel and nuclei_z, else --nuclei_channel and --nuclei_z, and read t 0 without projection.
// A row that sets a cell of the other analysis, or whose channel labels clash once made file-name safe, is an error.
//
def resolvePlaneLists(String image_id, String analysis, Map cells, Map plane_params) {
    def own = analysis == 'nuclei' ? [ 'nuclei_channel', 'nuclei_z' ] : [ 'channel', 'z', 't', 'projection' ]
    def foreign = cells.findAll { k, v -> v != null && !(k in own) }.keySet()
    if (foreign) {
        def allowed = own.collect { k -> "'${k}'" }.join(', ')
        error("Samplesheet row '${image_id}' (analysis '${analysis}') sets ${foreign.collect { k -> "'${k}'" }.join(', ')}, which ${foreign.size() == 1 ? 'applies' : 'apply'} only to ${analysis == 'nuclei' ? 'spot' : 'nuclei'} rows. A ${analysis} row takes the plane columns ${allowed}.")
    }
    def planes = analysis == 'nuclei'
        ? [
            channel   : rowPlaneList(image_id, cells, 'nuclei_channel', plane_params, 'nuclei_channel', 'label'),
            z         : rowPlaneList(image_id, cells, 'nuclei_z', plane_params, 'nuclei_z', 'index'),
            t         : [ 0 ],
            projection: [ 'none' ],
        ]
        : [
            channel   : rowPlaneList(image_id, cells, 'channel', plane_params, 'channel', 'label'),
            z         : rowPlaneList(image_id, cells, 'z', plane_params, 'z', 'index'),
            t         : rowPlaneList(image_id, cells, 't', plane_params, 't', 'index'),
            projection: rowPlaneList(image_id, cells, 'projection', plane_params, 'projection', 'projection'),
        ]
    def clashes = planes.channel.groupBy { c -> planeLabel(c) }.findAll { _name, labels -> labels.size() > 1 }
    if (clashes) {
        error("Samplesheet row '${image_id}': channel labels ${clashes.values().collect { labels -> labels.collect { l -> "'${l}'" }.join(' and ') }.join('; ')} give the same plane name '${clashes.keySet().join("', '")}' (characters other than A-Z, a-z, 0-9, '.' and '-' become '_'). Request one of them.")
    }
    return planes
}

//
// One wide plane tuple per requested plane of an image row: [ meta, zarr, channel, z, t, projection ], from the
// effective plane lists in meta.planes. A 'none' projection pairs with each z, a 'max' projection with no z, so a
// max projection is one plane per channel and time point. The plane meta drops meta.planes and adds the plane name
// (e.g. 'TMR_z10_t0', 'TMR_max_t0'), a unique id '<image_id>_<plane>', image_id, and the channel, z ('max' for a
// projection) and t the label OME-Zarr records with source_url as its link to the source.
//
def planeTuples(Map meta, zarr) {
    def planes = meta.planes
    def image = meta.findAll { k, _v -> k != 'planes' }
    def depths = planes.projection.collectMany { projection -> projection == 'max' ? [ [ projection, null ] ] : planes.z.collect { z -> [ projection, z ] } }
    return [ planes.channel, depths, planes.t ].combinations().collect { channel, depth, t ->
        def (projection, z) = depth
        def plane = "${planeLabel(channel)}_${projection == 'max' ? 'max' : "z${z}"}_t${t}".toString()
        [
            image + [ id: "${meta.id}_${plane}".toString(), image_id: meta.id, plane: plane, channel: channel, z: projection == 'max' ? 'max' : z, t: t, projection: projection, source_url: zarr ],
            zarr, channel, z, t, projection
        ]
    }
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
