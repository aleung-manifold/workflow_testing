version 1.0

import "../tasks/GermlineVariantDiscovery.wdl" as Calling
import "../tasks/Qc.wdl" as QC

task ParseSampleCSV {
  input {
    File sample_csv
  }

  command <<<
    python3 <<'CODE'
    import csv

    with open("~{sample_csv}") as f:
      reader = csv.DictReader(f)
      gvcfs = []
      indexes = []
      sample_ids = []
      for row in reader:
        sample_ids.append(row['BROAD_SAMPLE_ID'])
        gvcfs.append(row['FILTERED_GVCF_PATH'])
        indexes.append(row['FILTERED_GVCF_INDEX_PATH'])

    with open('sample_ids.txt', 'w') as f:
      f.write('\n'.join(sample_ids))
    with open('gvcf_paths.txt', 'w') as f:
      f.write('\n'.join(gvcfs))
    with open('gvcf_index_paths.txt', 'w') as f:
      f.write('\n'.join(indexes))
    CODE
  >>>

  output {
    Array[String] sample_ids = read_lines("sample_ids.txt")
    Array[String] gvcf_paths = read_lines("gvcf_paths.txt")
    Array[String] gvcf_index_paths = read_lines("gvcf_index_paths.txt")
  }

  runtime {
    docker: "python:3.9-slim"
    cpu: 1
    memory: "2 GiB"
  }
}

task GatherReblockResults {
  input {
    File original_sample_csv
    Array[String] sample_ids
    Array[File] reblocked_gvcf_paths
    Array[File] reblocked_gvcf_index_paths
  }

  command <<<
    python3 <<'CODE'
    import csv

    sample_ids = open("~{write_lines(sample_ids)}").read().strip().split('\n')
    gvcf_paths = open("~{write_lines(reblocked_gvcf_paths)}").read().strip().split('\n')
    index_paths = open("~{write_lines(reblocked_gvcf_index_paths)}").read().strip().split('\n')

    # Build lookup from sample ID to reblocked paths
    reblock_map = {}
    for sid, gvcf, idx in zip(sample_ids, gvcf_paths, index_paths):
      reblock_map[sid] = (gvcf, idx)

    # Read original CSV and append new columns
    with open("~{original_sample_csv}") as f:
      reader = csv.DictReader(f)
      fieldnames = reader.fieldnames + ['REBLOCKED_GVCF_PATH', 'REBLOCKED_GVCF_INDEX_PATH']
      rows = list(reader)

    for row in rows:
      sid = row['BROAD_SAMPLE_ID']
      if sid in reblock_map:
        row['REBLOCKED_GVCF_PATH'] = reblock_map[sid][0]
        row['REBLOCKED_GVCF_INDEX_PATH'] = reblock_map[sid][1]
      else:
        row['REBLOCKED_GVCF_PATH'] = ''
        row['REBLOCKED_GVCF_INDEX_PATH'] = ''

    # Reblock-only table
    with open('reblock_only.csv', 'w', newline='') as f:
      writer = csv.writer(f)
      writer.writerow(['BROAD_SAMPLE_ID', 'REBLOCKED_GVCF_PATH', 'REBLOCKED_GVCF_INDEX_PATH'])
      for sid, gvcf, idx in zip(sample_ids, gvcf_paths, index_paths):
        writer.writerow([sid, gvcf, idx])

    # Joined table (original + reblocked columns)
    with open('reblock_results.csv', 'w', newline='') as f:
      writer = csv.DictWriter(f, fieldnames=fieldnames)
      writer.writeheader()
      writer.writerows(rows)
    CODE
  >>>

  output {
    File results_csv = "reblock_results.csv"
    File reblock_only_csv = "reblock_only.csv"
  }

  runtime {
    docker: "python:3.9-slim"
    cpu: 1
    memory: "2 GiB"
  }
}

workflow BatchReblockGVCFs {

  input {
    File sample_csv

    # Shared reference files
    File ref_fasta
    File ref_fasta_index
    File ref_dict

    # Optional reblocking parameters
    File? calling_interval_list
    Float? tree_score_cutoff
    String? annotations_to_keep_command
    String? annotations_to_remove_command
    Boolean? move_filters_to_genotypes

    String cloud_provider
  }

  # Docker image selection
  String gatk_docker = if cloud_provider == "gcp"
    then "us.gcr.io/broad-gatk/gatk:4.6.1.0"
    else "broadinstitute/gatk:4.6.1.0"

  # Parse the sample CSV to get per-sample GVCF paths
  call ParseSampleCSV {
    input:
      sample_csv = sample_csv
  }

  # Scatter reblocking across all samples
  scatter (idx in range(length(ParseSampleCSV.sample_ids))) {
    String sample_id = ParseSampleCSV.sample_ids[idx]
    String gvcf_path = ParseSampleCSV.gvcf_paths[idx]
    String gvcf_index_path = ParseSampleCSV.gvcf_index_paths[idx]

    call Calling.Reblock as Reblock {
      input:
        gvcf = gvcf_path,
        gvcf_index = gvcf_index_path,
        ref_fasta = ref_fasta,
        ref_fasta_index = ref_fasta_index,
        ref_dict = ref_dict,
        output_vcf_filename = sample_id + ".rb.g.vcf.gz",
        docker_path = gatk_docker,
        tree_score_cutoff = tree_score_cutoff,
        annotations_to_keep_command = annotations_to_keep_command,
        annotations_to_remove_command = annotations_to_remove_command,
        move_filters_to_genotypes = select_first([move_filters_to_genotypes, false])
    }

    call QC.ValidateVCF as ValidateVCF {
      input:
        input_vcf = Reblock.output_vcf,
        input_vcf_index = Reblock.output_vcf_index,
        ref_fasta = ref_fasta,
        ref_fasta_index = ref_fasta_index,
        ref_dict = ref_dict,
        calling_interval_list = select_first([calling_interval_list, Reblock.output_vcf]),
        calling_interval_list_index = Reblock.output_vcf_index,
        calling_intervals_defined = defined(calling_interval_list),
        is_gvcf = true,
        extra_args = "--no-overlaps",
        docker_path = gatk_docker
    }
  }

  # Gather: produce results CSVs
  call GatherReblockResults {
    input:
      original_sample_csv = sample_csv,
      sample_ids = ParseSampleCSV.sample_ids,
      reblocked_gvcf_paths = Reblock.output_vcf,
      reblocked_gvcf_index_paths = Reblock.output_vcf_index
  }

  output {
    Array[String] sample_ids = ParseSampleCSV.sample_ids
    Array[File] reblocked_gvcfs = Reblock.output_vcf
    Array[File] reblocked_gvcf_indexes = Reblock.output_vcf_index
    File reblock_results_csv = GatherReblockResults.results_csv
    File reblock_only_csv = GatherReblockResults.reblock_only_csv
  }

  meta {
    description: "Batch reblocking workflow that reads a sample CSV and scatters ReblockGVCF across all samples."
    allowNestedInputs: true
  }
}
