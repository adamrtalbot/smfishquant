# adamrtalbot/smfishquant: Citations

## Pipeline framework

- [Nextflow](https://pubmed.ncbi.nlm.nih.gov/28398311/)

  > Di Tommaso P, Chatzou M, Floden EW, Barja PP, Palumbo E, Notredame C. Nextflow enables reproducible computational workflows. Nat Biotechnol. 2017 Apr 11;35(4):316-319. doi: 10.1038/nbt.3820. PubMed PMID: 28398311.

- [nf-core](https://pubmed.ncbi.nlm.nih.gov/32055031/)

  > Ewels PA, Peltzer A, Fillinger S, Patel H, Alneberg J, Wilm A, Garcia MU, Di Tommaso P, Nahnsen S. The nf-core framework for community-curated bioinformatics pipelines. Nat Biotechnol. 2020 Mar;38(3):276-278. doi: 10.1038/s41587-020-0439-x. PubMed PMID: 32055031.

  The pipeline uses the nf-core template, the nf-core tools and the nf-core modules `bioformats2raw` and `multiqc`.

## Tools

- [Bio-Formats and bioformats2raw](https://github.com/glencoesoftware/bioformats2raw)

  > Linkert M, Rueden CT, Allan C, Burel JM, Moore W, Patterson A, Loranger B, Moore J, Neves C, MacDonald D, Tarkowska A, Sticco C, Hill E, Rossner M, Eliceiri KW, Swedlow JR. Metadata matters: access to image data in the real world. J Cell Biol. 2010 May 31;189(5):777-82. doi: 10.1083/jcb.201004104.

- [Galaxy image analysis tools (BMCV)](https://github.com/BMCV/galaxy-image-analysis)

  The pipeline modules run the scripts of these Galaxy tools at these versions: `2d_histogram_equalization` 0.18.1+galaxy0, `2d_simple_filter` 1.12.0+galaxy1, `2d_auto_threshold` 0.18.1+galaxy3, `binary2labelimage` 0.5+galaxy0, `2d_feature_extraction` 0.18.1+galaxy0, `spot_detection_2d` 0.1+galaxy0, `points2labelimage` 0.4+galaxy0 and `overlay_images` 0.0.4+galaxy4.

  > The Galaxy Community. The Galaxy platform for accessible, reproducible, and collaborative data analyses: 2024 update. Nucleic Acids Res. 2024 Jul 5;52(W1):W83-W94. doi: 10.1093/nar/gkae410.

- [scikit-image](https://pubmed.ncbi.nlm.nih.gov/25024921/)

  > van der Walt S, Schönberger JL, Nunez-Iglesias J, Boulogne F, Warner JD, Yager N, Gouillart E, Yu T; scikit-image contributors. scikit-image: image processing in Python. PeerJ. 2014 Jun 19;2:e453. doi: 10.7717/peerj.453.

- [zarr-python](https://github.com/zarr-developers/zarr-python)

  > Miles A, et al. zarr-developers/zarr-python. Zenodo. doi: 10.5281/zenodo.3773450.

- [MultiQC](https://pubmed.ncbi.nlm.nih.gov/27312411/)

  > Ewels P, Magnusson M, Lundin S, Käller M. MultiQC: summarize analysis results for multiple tools and samples in a single report. Bioinformatics. 2016 Oct 1;32(19):3047-8. doi: 10.1093/bioinformatics/btw354. Epub 2016 Jun 16. PubMed PMID: 27312411; PubMed Central PMCID: PMC5039924.

- [GNU Wget](https://www.gnu.org/software/wget/)

  > A free software package for retrieving files using HTTP, HTTPS, FTP and FTPS. Free Software Foundation.

## Methods and data

- [Galaxy Training Network tutorial "2D spot detection"](https://training.galaxyproject.org/training-material/topics/imaging/tutorials/detection-of-mrna-in-s-cerevisiae/tutorial.html)

  The spot detection follows this tutorial.

  > Galaxy Training Network. 2D spot detection. Galaxy Training Materials.

- [WorkflowHub workflow 1259](https://doi.org/10.48546/workflowhub.workflow.1259.1)

  The nuclei segmentation follows this Galaxy workflow, "Nuclei counting with OMERO upload" (BMCV, MIT licence).

- [idr0047](https://idr.openmicroscopy.org/webclient/?show=project-503)

  > Neuert G, Munsky B, Tan RZ, Teytelman L, Khammash M, van Oudenaarden A. Systematic identification of signal-activated stochastic gene regulation. Science. 2013 Feb 1;339(6119):584-7. doi: 10.1126/science.1231456.

- [Image Data Resource (IDR)](https://idr.openmicroscopy.org)

  > Williams E, Moore J, Li SW, Rustici G, Tarkowska A, Chessel A, Leo S, Antal B, Ferguson RK, Sarkans U, Brazma A, Carazo Salas RE, Swedlow JR. The Image Data Resource: A Bioimage Data Integration and Publication Platform. Nat Methods. 2017 Aug;14(8):775-781. doi: 10.1038/nmeth.4326.

- [BBBC014](https://bbbc.broadinstitute.org/BBBC014)

  > Ljosa V, Sokolnicki KL, Carpenter AE. Annotated high-throughput microscopy image sets for validation. Nat Methods. 2012;9(7):637. doi: 10.1038/nmeth.2083. Broad Bioimage Benchmark Collection, CC BY 3.0. The nuclei example reads the copy at [Zenodo record 14205500](https://zenodo.org/records/14205500).

## Software packaging and containerisation tools

- [Anaconda](https://anaconda.com)

  > Anaconda Software Distribution. Computer software. Vers. 2-2.4.0. Anaconda, Nov. 2016. Web.

- [Bioconda](https://pubmed.ncbi.nlm.nih.gov/29967506/)

  > Grüning B, Dale R, Sjödin A, Chapman BA, Rowe J, Tomkins-Tinch CH, Valieris R, Köster J; Bioconda Team. Bioconda: sustainable and comprehensive software distribution for the life sciences. Nat Methods. 2018 Jul;15(7):475-476. doi: 10.1038/s41592-018-0046-7. PubMed PMID: 29967506.

- [BioContainers](https://pubmed.ncbi.nlm.nih.gov/28379341/)

  > da Veiga Leprevost F, Grüning B, Aflitos SA, Röst HL, Uszkoreit J, Barsnes H, Vaudel M, Moreno P, Gatto L, Weber J, Bai M, Jimenez RC, Sachsenberg T, Pfeuffer J, Alvarez RV, Griss J, Nesvizhskii AI, Perez-Riverol Y. BioContainers: an open-source and community-driven framework for software standardization. Bioinformatics. 2017 Aug 15;33(16):2580-2582. doi: 10.1093/bioinformatics/btx192. PubMed PMID: 28379341; PubMed Central PMCID: PMC5870671.

- [Docker](https://dl.acm.org/doi/10.5555/2600239.2600241)

  > Merkel, D. (2014). Docker: lightweight linux containers for consistent development and deployment. Linux Journal, 2014(239), 2. doi: 10.5555/2600239.2600241.

- [Singularity](https://pubmed.ncbi.nlm.nih.gov/28494014/)

  > Kurtzer GM, Sochat V, Bauer MW. Singularity: Scientific containers for mobility of compute. PLoS One. 2017 May 11;12(5):e0177459. doi: 10.1371/journal.pone.0177459. eCollection 2017. PubMed PMID: 28494014; PubMed Central PMCID: PMC5426675.
