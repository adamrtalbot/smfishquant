process EGRESS {
    container 'docker.io/library/buildpack-deps:22.04-curl'
    errorStrategy 'ignore'

    output:
    stdout

    script:
    '''
    P='pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_0min_im1.tif'
    probe() {
        label="$1"; url="$2"
        out=$(curl -sS -o /dev/null -I --connect-timeout 20 --max-time 40 -w '%{http_code} %{time_connect} %{remote_ip}' "$url" 2>.err); rc=$?
        echo "ROW | $label | $url | $out | exit=$rc | $(tr '\\n' ' ' < .err)"
    }
    echo "hostname: $(hostname)"
    echo "private_ip: $(hostname -I 2>/dev/null)"
    TOKEN=$(curl -sS -m 5 -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' 2>&1)
    echo "imds_instance_type: $(curl -sS -m 5 -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-type 2>&1)"
    echo "imds_mac_subnet: $(curl -sS -m 5 -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/network/interfaces/macs/ 2>&1 | head -1)"
    echo "dns ftp.ebi.ac.uk: $(getent hosts ftp.ebi.ac.uk 2>&1 | tr '\\n' ' ') exit=$?"
    echo "egress_ip: $(curl -sS -m 20 https://checkip.amazonaws.com 2>&1)"
    probe http-ebi "http://ftp.ebi.ac.uk/$P"
    for i in 1 2 3 4 5; do probe "https-ebi-$i" "https://ftp.ebi.ac.uk/$P"; done
    probe http-example http://example.org
    probe https-example https://example.org
    probe https-livingobjects https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr/.zattrs
    probe https-s3 https://s3.eu-west-2.amazonaws.com
    exit 0
    '''
}

workflow {
    EGRESS() | view
}
